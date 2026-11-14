"""Staff side: the review desk, assignment, field verification, enforcement, statistics."""
from collections import Counter, defaultdict
from statistics import median

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile
from pydantic import BaseModel, Field
from sqlalchemy import or_, select
from sqlalchemy.orm import Session, selectinload

from .. import audit, rbac, serializers, settings_store, workflow
from ..db import get_db
from ..models import AuditLog, EnforcementAction, Message, Report, User, now
from ..security import current_user, require
from ..services import ai, media

router = APIRouter(tags=["cases"])

ENFORCEMENT_KINDS = ("warning", "restoration_order", "fine", "arrest", "court")


def _names(db: Session) -> dict[str, str]:
    return {u.id: u.name for u in db.scalars(select(User).where(User.role != "reporter"))}


def _load(db: Session, case_id: str, user: User) -> Report:
    report = db.get(Report, case_id)
    if report is None:
        raise HTTPException(404, "Case not found.")
    if not rbac.can(user.role, rbac.CASE_READ) and report.assigned_to != user.id:
        raise HTTPException(404, "Case not found.")
    return report


def _rules(db: Session) -> dict:
    return settings_store.get(db, "points_rules")


@router.get("/cases")
def list_cases(status: str | None = None, triage: str | None = None, category: str | None = None,
               in_buffer: bool | None = None, mine: bool = False, q: str | None = None,
               limit: int = 100, offset: int = 0,
               user: User = Depends(require(rbac.CASE_READ, rbac.CASE_READ_ASSIGNED)), db: Session = Depends(get_db)):
    query = select(Report).options(selectinload(Report.evidence))
    if not rbac.can(user.role, rbac.CASE_READ) or mine:
        query = query.where(Report.assigned_to == user.id)
    if status:
        query = query.where(Report.status.in_(status.split(",")))
    if triage:
        query = query.where(Report.triage == triage)
    if category:
        query = query.where(Report.category == category)
    if in_buffer is not None:
        query = query.where(Report.in_buffer.is_(in_buffer))
    if q:
        like = f"%{q.strip()}%"
        query = query.where(or_(Report.tracking_code.ilike(like), Report.description.ilike(like)))
    rows = db.scalars(query.order_by(Report.priority.desc(), Report.received_at.desc())
                      .limit(min(limit, 500)).offset(offset)).all()
    return {"cases": [serializers.case_row(r) for r in rows]}


@router.get("/cases/{case_id}")
def get_case(case_id: str, user: User = Depends(require(rbac.CASE_READ, rbac.CASE_READ_ASSIGNED)),
             db: Session = Depends(get_db)):
    return serializers.case_detail(_load(db, case_id, user), _names(db))


class ReviewIn(BaseModel):
    decision: str = Field(pattern="^(accept|reject|request_info)$")
    note: str = Field(default="", max_length=2000)
    category: str | None = None
    structure_status: str | None = Field(default=None, pattern="^(unknown|historical|new)$")


@router.post("/cases/{case_id}/review")
def review(case_id: str, body: ReviewIn, request: Request, user: User = Depends(require(rbac.CASE_REVIEW)),
           db: Session = Depends(get_db)):
    """The human decision. AI output is shown beside the evidence but never decides."""
    report = _load(db, case_id, user)
    if body.decision in ("reject", "request_info") and len(body.note.strip()) < 5:
        raise HTTPException(422, "Give the reporter a short reason.")
    detail: dict = {"decision": body.decision}
    if body.category and body.category in ai.CATEGORIES and body.category != report.category:
        detail["category_changed"] = [report.category, body.category]
        report.category = body.category
    if body.structure_status:
        report.structure_status = body.structure_status

    if body.decision == "accept":
        workflow.move(db, report, "accepted", actor=user, note=body.note or "Confirmed by a review officer.",
                      points_rules=_rules(db))
    elif body.decision == "reject":
        report.resolution_note = body.note
        workflow.move(db, report, "rejected", actor=user, note=body.note, points_rules=_rules(db))
    else:
        workflow.add_event(db, report, "info_requested", body.note, user)
        if report.reporter_id:
            db.add(Message(kind="case", title="An officer needs more detail", body=body.note, audience="user",
                           user_id=report.reporter_id, report_id=report.id))
    audit.record(db, "case.review", actor=user, entity="report", entity_id=report.id, detail=detail, request=request)
    db.commit()
    return serializers.case_detail(report, _names(db))


class AssignIn(BaseModel):
    officer_id: str
    note: str = Field(default="", max_length=1000)


@router.post("/cases/{case_id}/assign")
def assign(case_id: str, body: AssignIn, request: Request, user: User = Depends(require(rbac.CASE_ASSIGN)),
           db: Session = Depends(get_db)):
    report = _load(db, case_id, user)
    officer = db.get(User, body.officer_id)
    if officer is None or not officer.is_active or not rbac.can(officer.role, rbac.CASE_VERIFY):
        raise HTTPException(422, "Choose an active officer who can do field visits.")
    report.assigned_to = officer.id
    if report.status == "assigned":  # re-assignment keeps the status
        workflow.add_event(db, report, "reassigned", body.note, user, public=False)
    else:
        workflow.move(db, report, "assigned", actor=user, note=body.note or "Given to a field officer.",
                      points_rules=_rules(db))
    db.add(Message(kind="case", title="New case assigned to you", body=f"{report.tracking_code}: {report.category}",
                   audience="user", user_id=officer.id, report_id=report.id))
    audit.record(db, "case.assign", actor=user, entity="report", entity_id=report.id,
                 detail={"officer_id": officer.id}, request=request)
    db.commit()
    return serializers.case_detail(report, _names(db))


@router.post("/cases/{case_id}/verify")
async def verify(case_id: str, request: Request, confirmed: bool = Form(...), note: str = Form(...),
                 structure_status: str | None = Form(None), photo: UploadFile | None = File(None),
                 user: User = Depends(require(rbac.CASE_VERIFY)), db: Session = Depends(get_db)):
    """Field officer's finding from the site visit, with an optional photo."""
    report = _load(db, case_id, user)
    if report.assigned_to != user.id and not rbac.can(user.role, rbac.CASE_ASSIGN):
        raise HTTPException(403, "Only the assigned officer can file the site finding.")
    if len(note.strip()) < 5:
        raise HTTPException(422, "Describe what you found on site.")
    if structure_status in ("unknown", "historical", "new"):
        report.structure_status = structure_status
    if photo is not None and photo.filename:
        row, _ = await media.store(photo, report.id, "field_photo", None, user.id)
        db.add(row)
    finding = "Confirmed on site. " if confirmed else "Not confirmed on site. "
    workflow.move(db, report, "field_verified", actor=user, note=finding + note.strip(), points_rules=_rules(db))
    audit.record(db, "case.verify", actor=user, entity="report", entity_id=report.id,
                 detail={"confirmed": confirmed}, request=request)
    db.commit()
    return serializers.case_detail(report, _names(db))


class NoteIn(BaseModel):
    note: str = Field(min_length=5, max_length=2000)


@router.post("/cases/{case_id}/resolve")
def resolve(case_id: str, body: NoteIn, request: Request, user: User = Depends(require(rbac.CASE_RESOLVE)),
            db: Session = Depends(get_db)):
    report = _load(db, case_id, user)
    report.resolution_note = body.note
    workflow.move(db, report, "resolved", actor=user, note=body.note, points_rules=_rules(db))
    audit.record(db, "case.resolve", actor=user, entity="report", entity_id=report.id, request=request)
    db.commit()
    return serializers.case_detail(report, _names(db))


@router.post("/cases/{case_id}/reopen")
def reopen(case_id: str, body: NoteIn, request: Request, user: User = Depends(require(rbac.CASE_RESOLVE)),
           db: Session = Depends(get_db)):
    report = _load(db, case_id, user)
    workflow.move(db, report, "under_review", actor=user, note="Reopened. " + body.note, points_rules=_rules(db))
    audit.record(db, "case.reopen", actor=user, entity="report", entity_id=report.id, request=request)
    db.commit()
    return serializers.case_detail(report, _names(db))


class EnforcementIn(BaseModel):
    kind: str
    note: str = Field(default="", max_length=2000)
    amount_ugx: int | None = Field(default=None, ge=0)


@router.post("/cases/{case_id}/enforcement")
def add_enforcement(case_id: str, body: EnforcementIn, request: Request,
                    user: User = Depends(require(rbac.CASE_ENFORCE)), db: Session = Depends(get_db)):
    report = _load(db, case_id, user)
    if body.kind not in ENFORCEMENT_KINDS:
        raise HTTPException(422, "Unknown enforcement step.")
    db.add(EnforcementAction(report_id=report.id, kind=body.kind, note=body.note, amount_ugx=body.amount_ugx,
                             actor_id=user.id))
    workflow.add_event(db, report, f"enforcement_{body.kind}", body.note, user, public=False)
    audit.record(db, "case.enforcement", actor=user, entity="report", entity_id=report.id,
                 detail={"kind": body.kind, "amount_ugx": body.amount_ugx}, request=request)
    db.commit()
    db.refresh(report)
    return serializers.case_detail(report, _names(db))


@router.get("/cases/{case_id}/evidence-pack")
def evidence_pack(case_id: str, request: Request, user: User = Depends(require(rbac.CASE_ENFORCE, rbac.CASE_REVIEW)),
                  db: Session = Depends(get_db)):
    """Everything a court needs in one document, with integrity checks run at request time."""
    report = _load(db, case_id, user)
    detail = serializers.case_detail(report, _names(db))
    for item, row in zip(detail["evidence"], report.evidence):
        item["file_intact"] = media.verify(row)
    trail = db.scalars(select(AuditLog).where(AuditLog.entity == "report", AuditLog.entity_id == report.id)
                       .order_by(AuditLog.id)).all()
    audit.record(db, "case.evidence_pack", actor=user, entity="report", entity_id=report.id, request=request)
    db.commit()
    return {"case": detail, "audit_trail": [serializers.audit(a) for a in trail],
            "generated_at": serializers.iso(now()), "generated_by": user.name,
            "notice": "AI screening is advisory. Findings and decisions were made by the named officers."}




@router.get("/officers")
def officers(user: User = Depends(require(rbac.CASE_ASSIGN)), db: Session = Depends(get_db)):
    rows = db.scalars(select(User).where(User.is_active.is_(True), User.role.in_(("field_officer", "supervisor")))).all()
    load = Counter(r for r in db.scalars(select(Report.assigned_to).where(Report.status == "assigned")) if r)
    return {"officers": [{"id": u.id, "name": u.name, "role": u.role, "open_cases": load.get(u.id, 0)} for u in rows]}


@router.get("/stats/overview")
def overview(user: User = Depends(require(rbac.ANALYTICS)), db: Session = Depends(get_db)):
    """Numbers for the dashboard: totals, monthly trend, hot spots and response time."""
    reports = db.scalars(select(Report).options(selectinload(Report.events))).all()
    by_month: dict[str, Counter] = defaultdict(Counter)
    hotspots: Counter = Counter()
    hours_to_decision: list[float] = []
    for r in reports:
        by_month[r.received_at.strftime("%Y-%m")][r.category] += 1
        if r.in_buffer:
            hotspots[(round(r.lat, 3), round(r.lng, 3))] += 1
        decided = next((e.at for e in r.events if e.type in ("accepted", "rejected")), None)
        if decided:
            hours_to_decision.append((decided - r.received_at).total_seconds() / 3600)
    open_states = ("submitted", "under_review", "accepted", "assigned", "field_verified")
    return {
        "total": len(reports),
        "open": sum(r.status in open_states for r in reports),
        "in_buffer": sum(bool(r.in_buffer) for r in reports),
        "urgent_open": sum(r.priority == "urgent" and r.status in open_states for r in reports),
        "by_status": Counter(r.status for r in reports),
        "by_category": Counter(r.category for r in reports),
        "by_triage": Counter(r.triage for r in reports if r.status in ("submitted", "under_review")),
        "by_reporter": Counter(serializers.reporter_kind(r) for r in reports),
        "by_month": [{"month": m, "total": sum(c.values()), "categories": c} for m, c in sorted(by_month.items())][-12:],
        "hotspots": [{"lat": k[0], "lng": k[1], "count": n} for k, n in hotspots.most_common(8)],
        "median_hours_to_decision": round(median(hours_to_decision), 1) if hours_to_decision else None,
    }
