"""Reporter side: send a report (with or without an account) and follow it."""
import json
import secrets
import time
from collections import defaultdict, deque
from datetime import datetime, timezone

from fastapi import APIRouter, BackgroundTasks, Depends, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field, ValidationError
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from .. import audit, rbac, serializers, settings_store, workflow
from ..config import get_settings
from ..db import SessionLocal, get_db
from ..models import Boundary, Evidence, PointsEntry, Report, User
from ..security import client_ip, optional_user
from ..services import ai, geo, media, rewards, triage
from .auth import normalise_email, normalise_phone

router = APIRouter(tags=["reports"])

_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  # no look-alikes (0/O, 1/I/L)
_recent: dict[str, deque] = defaultdict(deque)


def new_tracking_code() -> str:
    part = lambda n: "".join(secrets.choice(_ALPHABET) for _ in range(n))
    return f"RWZ-{part(4)}-{part(3)}"


def _throttle(key: str) -> None:
    """Soft limit on anonymous submissions per source, to blunt spam."""
    limit, window, stamp = get_settings().anonymous_reports_per_hour, _recent[key], time.time()
    while window and stamp - window[0] > 3600:
        window.popleft()
    if len(window) >= limit:
        raise HTTPException(429, "Too many reports from this phone in the last hour. Try again later.")
    window.append(stamp)


class ReportIn(BaseModel):
    id: str = Field(min_length=16, max_length=36, pattern=r"^[0-9a-fA-F-]+$")
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    accuracy_m: float | None = Field(default=None, ge=0)
    captured_at: datetime
    category: str | None = None
    description: str = Field(default="", max_length=2000)
    contact_phone: str | None = None
    contact_email: str | None = None
    device_id: str | None = Field(default=None, max_length=64)
    photo_sha256: str | None = None


def active_boundary(db: Session) -> Boundary | None:
    return db.scalars(select(Boundary).where(Boundary.active.is_(True)).order_by(Boundary.updated_at.desc())).first()


def screen_report(report_id: str) -> None:
    """Runs after the response is sent, so the phone is never kept waiting on the model."""
    with SessionLocal() as db:
        report = db.get(Report, report_id)
        if report is None:
            return
        photo = next((e for e in report.evidence if e.kind == "photo"), None)
        result = ai.Screening(status="unavailable")
        if photo is not None:
            data = (media.media_root() / photo.path).read_bytes()
            result = ai.get_classifier(db).classify(data, photo.mime, report.description)
        report.ai_status, report.ai_category = result.status, result.category
        report.ai_confidence, report.ai_summary = result.confidence, result.summary
        report.ai_flags, report.ai_provider = result.flags, result.provider
        triage.apply(report, settings_store.get(db, "thresholds"))
        if report.status == "submitted":
            workflow.move(db, report, "under_review", actor=None, note="Photo screened. Waiting for an officer.",
                          points_rules=settings_store.get(db, "points_rules"))
        audit.record(db, "report.screened", entity="report", entity_id=report.id, actor_label="system",
                     detail={"ai_status": result.status, "category": result.category,
                             "confidence": result.confidence, "triage": report.triage})
        db.commit()


@router.post("/reports", status_code=201)
async def create_report(
    request: Request, background: BackgroundTasks,
    payload: str = Form(...), photo: UploadFile = File(...), voice: UploadFile | None = File(None),
    user: User | None = Depends(optional_user), db: Session = Depends(get_db),
):
    try:
        body = ReportIn(**json.loads(payload))
    except (ValueError, ValidationError) as exc:
        raise HTTPException(422, f"The report details are not valid: {exc}") from exc

    # Offline phones retry until they hear back, so the same report can arrive twice.
    existing = db.get(Report, body.id)
    if existing is not None:
        return {"report": serializers.report_public(existing), "duplicate": True}

    if user is None:
        _throttle(body.device_id or client_ip(request))
    if body.category and body.category not in ai.CATEGORIES:
        body.category = None

    captured = body.captured_at.astimezone(timezone.utc).replace(tzinfo=None) if body.captured_at.tzinfo else body.captured_at
    report = Report(
        id=body.id, tracking_code=new_tracking_code(),
        reporter_id=user.id if user and user.role == "reporter" else None,
        contact_phone=normalise_phone(body.contact_phone), contact_email=normalise_email(body.contact_email),
        device_id=body.device_id, category_reported=body.category, category=body.category or "other",
        description=body.description.strip(), lat=body.lat, lng=body.lng, accuracy_m=body.accuracy_m,
        captured_at=captured,
    )
    boundary = active_boundary(db)
    if boundary:
        report.buffer_distance_m, report.in_buffer = geo.check_buffer(
            body.lat, body.lng, boundary.points, boundary.buffer_m, boundary.half_width_m)

    photo_row, _ = await media.store(photo, report.id, "photo", body.photo_sha256, report.reporter_id)
    db.add(report)
    db.add(photo_row)
    if voice is not None and voice.filename:
        voice_row, _ = await media.store(voice, report.id, "voice", None, report.reporter_id)
        db.add(voice_row)

    workflow.add_event(db, report, "submitted", "Report received.")
    db.flush()
    rewards.settle(db, report, settings_store.get(db, "points_rules"))
    audit.record(db, "report.created", actor=user, entity="report", entity_id=report.id, request=request,
                 detail={"tracking_code": report.tracking_code, "reporter": serializers.reporter_kind(report),
                         "in_buffer": report.in_buffer})
    db.commit()
    background.add_task(screen_report, report.id)
    return {"report": serializers.report_public(report), "duplicate": False}


def _points(db: Session, report: Report) -> int:
    if not report.reporter_id:
        return 0
    return db.scalar(select(func.coalesce(func.sum(PointsEntry.delta), 0)).where(
        PointsEntry.report_id == report.id, PointsEntry.user_id == report.reporter_id)) or 0


@router.get("/reports/mine")
def my_reports(user: User | None = Depends(optional_user), db: Session = Depends(get_db)):
    if user is None:
        raise HTTPException(401, "Sign in to see your reports.")
    rows = db.scalars(select(Report).where(Report.reporter_id == user.id).order_by(Report.received_at.desc())).all()
    return {"reports": [serializers.report_public(r, _points(db, r)) for r in rows]}


class TrackIn(BaseModel):
    codes: list[str] = Field(max_length=100)


@router.post("/reports/track")
def track(body: TrackIn, db: Session = Depends(get_db)):
    """Lets a phone refresh the reports it sent, signed in or not, in one request."""
    codes = [c.strip().upper() for c in body.codes]
    rows = db.scalars(select(Report).where(Report.tracking_code.in_(codes))).all()
    return {"reports": [serializers.report_public(r, _points(db, r)) for r in rows]}


@router.get("/media/{evidence_id}")
def get_media(evidence_id: str, thumb: bool = False, user: User | None = Depends(optional_user),
              db: Session = Depends(get_db)):
    """Evidence is private: staff with case access, or the reporter who owns it."""
    item = db.get(Evidence, evidence_id)
    if item is None or user is None:
        raise HTTPException(404, "Not found.")
    report = item.report
    staff_all = rbac.can(user.role, rbac.CASE_READ)
    staff_assigned = rbac.can(user.role, rbac.CASE_READ_ASSIGNED) and report.assigned_to == user.id
    if not (staff_all or staff_assigned or report.reporter_id == user.id):
        raise HTTPException(404, "Not found.")
    rel = item.thumb_path if thumb and item.thumb_path else item.path
    return FileResponse(media.media_root() / rel, media_type="image/jpeg" if thumb and item.thumb_path else item.mime,
                        headers={"Cache-Control": "private, max-age=86400"})
