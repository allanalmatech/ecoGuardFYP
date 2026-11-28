"""Administration: people, broadcasts, sponsors, rewards, the audit trail and the river boundary."""
import csv
import io
import json
import subprocess
from datetime import datetime, timedelta
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from .. import audit, rbac, serializers, settings_store
from ..db import get_db
from ..models import Ad, AuditLog, Boundary, Message, PointsEntry, Redemption, Reward, User, now
from ..security import hash_password, require
from ..services import geo
from .auth import find_by_identifier, normalise_email, normalise_phone
from .content import voucher_code
from .reports import active_boundary

router = APIRouter(prefix="/admin", tags=["admin"])


# ---- people -----------------------------------------------------------------

class UserIn(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    identifier: str
    password: str = Field(min_length=8, max_length=128)
    role: str
    organisation: str | None = None


class UserPatch(BaseModel):
    name: str | None = None
    role: str | None = None
    organisation: str | None = None
    is_active: bool | None = None
    password: str | None = Field(default=None, min_length=8, max_length=128)


@router.get("/users")
def users(role: str | None = None, q: str | None = None, staff: bool = False,
          _: User = Depends(require(rbac.USERS)), db: Session = Depends(get_db)):
    query = select(User)
    if role:
        query = query.where(User.role == role)
    if staff:
        query = query.where(User.role != "reporter")
    if q:
        like = f"%{q}%"
        query = query.where(User.name.ilike(like) | User.email.ilike(like) | User.phone.ilike(like))
    rows = db.scalars(query.order_by(User.created_at.desc()).limit(300)).all()
    return {"users": [serializers.user(u) for u in rows],
            "roles": [{"key": k, "label": rbac.ROLE_LABELS[k], "permissions": sorted(v)}
                      for k, v in rbac.ROLE_PERMISSIONS.items()]}


@router.post("/users", status_code=201)
def create_user(body: UserIn, request: Request, actor: User = Depends(require(rbac.USERS)), db: Session = Depends(get_db)):
    if body.role not in rbac.ROLE_PERMISSIONS:
        raise HTTPException(422, "Unknown role.")
    email, phone = normalise_email(body.identifier), normalise_phone(body.identifier)
    if not email and not phone:
        raise HTTPException(422, "Enter a valid phone number or e-mail address.")
    if find_by_identifier(db, body.identifier):
        raise HTTPException(409, "Someone already uses those details.")
    user = User(name=body.name.strip(), email=email, phone=phone, role=body.role,
                organisation=body.organisation, password_hash=hash_password(body.password),
                contact_verified=True)  # the administrator vouches for accounts they create
    db.add(user)
    db.flush()
    audit.record(db, "user.create", actor=actor, entity="user", entity_id=user.id,
                 detail={"role": user.role}, request=request)
    db.commit()
    return serializers.user(user)


@router.patch("/users/{user_id}")
def update_user(user_id: str, body: UserPatch, request: Request, actor: User = Depends(require(rbac.USERS)),
                db: Session = Depends(get_db)):
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(404, "User not found.")
    if user.id == actor.id and (body.is_active is False or (body.role and body.role != actor.role)):
        raise HTTPException(409, "You cannot remove your own access. Ask another administrator.")
    changes = {}
    if body.role is not None:
        if body.role not in rbac.ROLE_PERMISSIONS:
            raise HTTPException(422, "Unknown role.")
        changes["role"] = [user.role, body.role]
        user.role = body.role
    if body.is_active is not None and body.is_active != user.is_active:
        changes["is_active"] = body.is_active
        user.is_active = body.is_active
    if body.name:
        user.name = body.name.strip()
    if body.organisation is not None:
        user.organisation = body.organisation
    if body.password:
        user.password_hash = hash_password(body.password)
        changes["password_reset"] = True
    audit.record(db, "user.update", actor=actor, entity="user", entity_id=user.id, detail=changes, request=request)
    db.commit()
    return serializers.user(user)


# ---- broadcasts ---------------------------------------------------------------

class BroadcastIn(BaseModel):
    title: str = Field(min_length=3, max_length=160)
    body: str = Field(min_length=3, max_length=4000)
    kind: str = Field(default="news", pattern="^(news|alert|update)$")
    audience: str = Field(default="all", pattern="^(all|reporters|staff)$")


@router.get("/messages")
def broadcasts(_: User = Depends(require(rbac.MESSAGES_SEND)), db: Session = Depends(get_db)):
    rows = db.scalars(select(Message).where(Message.audience != "user").order_by(Message.at.desc()).limit(200)).all()
    return {"messages": [serializers.message(m) for m in rows]}


@router.post("/messages", status_code=201)
def send_broadcast(body: BroadcastIn, request: Request, actor: User = Depends(require(rbac.MESSAGES_SEND)),
                   db: Session = Depends(get_db)):
    msg = Message(**body.model_dump(), created_by=actor.id)
    db.add(msg)
    db.flush()
    audit.record(db, "message.broadcast", actor=actor, entity="message", entity_id=msg.id,
                 detail={"audience": msg.audience, "kind": msg.kind}, request=request)
    db.commit()
    return serializers.message(msg)


@router.delete("/messages/{message_id}", status_code=204)
def delete_broadcast(message_id: str, request: Request, actor: User = Depends(require(rbac.MESSAGES_SEND)),
                     db: Session = Depends(get_db)):
    msg = db.get(Message, message_id)
    if msg is not None and msg.audience != "user":
        db.delete(msg)
        audit.record(db, "message.delete", actor=actor, entity="message", entity_id=message_id, request=request)
        db.commit()


# ---- sponsors -----------------------------------------------------------------

class AdIn(BaseModel):
    sponsor: str = Field(min_length=2, max_length=120)
    title: str = Field(min_length=2, max_length=120)
    body: str = Field(default="", max_length=400)
    cta_label: str = Field(default="", max_length=40)
    cta_url: str = Field(default="", max_length=255)
    placement: str = Field(default="home", pattern="^(home|wallet|inbox)$")
    starts_at: datetime | None = None
    ends_at: datetime | None = None
    active: bool = True
    fee_ugx: int = Field(default=0, ge=0)


def _naive(value: datetime | None) -> datetime | None:
    return value.replace(tzinfo=None) if value else None


@router.get("/ads")
def ads(_: User = Depends(require(rbac.ADS)), db: Session = Depends(get_db)):
    rows = db.scalars(select(Ad).order_by(Ad.starts_at.desc())).all()
    return {"ads": [serializers.ad(a, admin=True) for a in rows],
            "revenue_ugx": sum(a.fee_ugx for a in rows)}


@router.post("/ads", status_code=201)
def create_ad(body: AdIn, request: Request, actor: User = Depends(require(rbac.ADS)), db: Session = Depends(get_db)):
    data = body.model_dump()
    data["starts_at"], data["ends_at"] = _naive(body.starts_at) or now(), _naive(body.ends_at)
    ad = Ad(**data)
    db.add(ad)
    db.flush()
    audit.record(db, "ad.create", actor=actor, entity="ad", entity_id=ad.id,
                 detail={"sponsor": ad.sponsor, "fee_ugx": ad.fee_ugx}, request=request)
    db.commit()
    return serializers.ad(ad, admin=True)


@router.put("/ads/{ad_id}")
def update_ad(ad_id: str, body: AdIn, request: Request, actor: User = Depends(require(rbac.ADS)),
              db: Session = Depends(get_db)):
    ad = db.get(Ad, ad_id)
    if ad is None:
        raise HTTPException(404, "Advert not found.")
    for key, value in body.model_dump().items():
        if key == "starts_at":
            value = _naive(value) or ad.starts_at
        elif key == "ends_at":
            value = _naive(value)
        setattr(ad, key, value)
    audit.record(db, "ad.update", actor=actor, entity="ad", entity_id=ad.id, detail={"active": ad.active}, request=request)
    db.commit()
    return serializers.ad(ad, admin=True)


# ---- rewards ------------------------------------------------------------------

class RewardIn(BaseModel):
    title: str = Field(min_length=2, max_length=120)
    description: str = Field(default="", max_length=600)
    kind: str = Field(pattern="^(voucher|green_tech)$")
    partner: str = Field(default="", max_length=120)
    cost_points: int = Field(gt=0)
    stock: int = Field(ge=0)
    active: bool = True


@router.get("/rewards")
def rewards_admin(_: User = Depends(require(rbac.REWARDS)), db: Session = Depends(get_db)):
    catalogue = db.scalars(select(Reward).order_by(Reward.cost_points)).all()
    titles = {r.id: r.title for r in catalogue}
    names = {u.id: u.name for u in db.scalars(select(User).where(User.role == "reporter"))}
    redemptions = db.scalars(select(Redemption).order_by(Redemption.at.desc()).limit(200)).all()
    issued = db.scalar(select(func.coalesce(func.sum(PointsEntry.delta), 0)).where(PointsEntry.delta > 0)) or 0
    return {"rewards": [serializers.reward(r) for r in catalogue],
            "redemptions": [serializers.redemption(x, titles.get(x.reward_id, ""), names.get(x.user_id, "")) for x in redemptions],
            "points_issued": issued, "points_rules": settings_store.get(db, "points_rules")}


@router.post("/rewards", status_code=201)
def create_reward(body: RewardIn, request: Request, actor: User = Depends(require(rbac.REWARDS)), db: Session = Depends(get_db)):
    reward = Reward(**body.model_dump())
    db.add(reward)
    db.flush()
    audit.record(db, "reward.create", actor=actor, entity="reward", entity_id=reward.id, request=request)
    db.commit()
    return serializers.reward(reward)


@router.put("/rewards/{reward_id}")
def update_reward(reward_id: str, body: RewardIn, request: Request, actor: User = Depends(require(rbac.REWARDS)),
                  db: Session = Depends(get_db)):
    reward = db.get(Reward, reward_id)
    if reward is None:
        raise HTTPException(404, "Reward not found.")
    for key, value in body.model_dump().items():
        setattr(reward, key, value)
    audit.record(db, "reward.update", actor=actor, entity="reward", entity_id=reward.id, request=request)
    db.commit()
    return serializers.reward(reward)


class DecisionIn(BaseModel):
    approve: bool


@router.post("/redemptions/{redemption_id}/decide")
def decide_redemption(redemption_id: str, body: DecisionIn, request: Request,
                      actor: User = Depends(require(rbac.REWARDS)), db: Session = Depends(get_db)):
    item = db.get(Redemption, redemption_id)
    if item is None or item.status != "pending":
        raise HTTPException(409, "This request has already been decided.")
    reward = db.get(Reward, item.reward_id)
    item.decided_at = now()
    if body.approve:
        item.status, item.code = "approved", voucher_code()
        text = f"Your reward '{reward.title}' is ready. Show this code to collect it: {item.code}"
    else:
        item.status = "rejected"
        reward.stock += 1
        db.add(PointsEntry(user_id=item.user_id, delta=item.points, reason="refund", report_id=f"rf:{item.id}"))
        text = f"Your request for '{reward.title}' was not approved. Your points are back in your wallet."
    db.add(Message(kind="update", title="Reward update", body=text, audience="user", user_id=item.user_id))
    audit.record(db, "reward.decide", actor=actor, entity="redemption", entity_id=item.id,
                 detail={"approved": body.approve}, request=request)
    db.commit()
    return serializers.redemption(item, reward.title)


# ---- audit trail --------------------------------------------------------------

def _audit_query(action: str | None, actor_id: str | None, entity_id: str | None, since: datetime | None,
                 until: datetime | None):
    query = select(AuditLog)
    if action:
        query = query.where(AuditLog.action.like(f"{action}%"))
    if actor_id:
        query = query.where(AuditLog.actor_id == actor_id)
    if entity_id:
        query = query.where(AuditLog.entity_id == entity_id)
    if since:
        query = query.where(AuditLog.at >= _naive(since))
    if until:
        query = query.where(AuditLog.at <= _naive(until))
    return query


@router.get("/audit")
def audit_list(action: str | None = None, actor_id: str | None = None, entity_id: str | None = None,
               since: datetime | None = None, until: datetime | None = None, limit: int = 100, offset: int = 0,
               _: User = Depends(require(rbac.AUDIT_READ)), db: Session = Depends(get_db)):
    query = _audit_query(action, actor_id, entity_id, since, until)
    total = db.scalar(select(func.count()).select_from(query.subquery()))
    rows = db.scalars(query.order_by(AuditLog.id.desc()).limit(min(limit, 500)).offset(offset)).all()
    oldest = db.scalar(select(func.min(AuditLog.at)))
    return {"total": total, "logs": [serializers.audit(a) for a in rows], "oldest": serializers.iso(oldest)}


@router.get("/audit/export")
def audit_export(action: str | None = None, actor_id: str | None = None, since: datetime | None = None,
                 until: datetime | None = None, request: Request = None,
                 actor: User = Depends(require(rbac.AUDIT_READ)), db: Session = Depends(get_db)):
    rows = db.scalars(_audit_query(action, actor_id, None, since, until).order_by(AuditLog.id)).all()
    out = io.StringIO()
    writer = csv.writer(out)
    writer.writerow(["id", "at_utc", "actor", "role", "action", "entity", "entity_id", "detail", "ip", "hash"])
    for a in rows:
        writer.writerow([a.id, a.at.isoformat(), a.actor_label, a.role, a.action, a.entity, a.entity_id, a.detail, a.ip, a.hash])
    audit.record(db, "audit.export", actor=actor, detail={"rows": len(rows)}, request=request)
    db.commit()
    return StreamingResponse(iter([out.getvalue()]), media_type="text/csv",
                             headers={"Content-Disposition": "attachment; filename=ecoguard-audit.csv"})


@router.get("/audit/verify")
def audit_verify(_: User = Depends(require(rbac.AUDIT_READ)), db: Session = Depends(get_db)):
    return audit.verify_chain(db)


class PurgeIn(BaseModel):
    older_than_days: int = Field(ge=30, description="Logs newer than 30 days can never be deleted.")


@router.post("/audit/purge")
def audit_purge(body: PurgeIn, request: Request, actor: User = Depends(require(rbac.AUDIT_PURGE)),
                db: Session = Depends(get_db)):
    """Deletes old logs. The deletion is itself logged, with the count and cut-off date."""
    cutoff = now() - timedelta(days=body.older_than_days)
    deleted = db.execute(delete(AuditLog).where(AuditLog.at < cutoff)).rowcount
    audit.record(db, "audit.purge", actor=actor, request=request,
                 detail={"older_than_days": body.older_than_days, "deleted": deleted, "cutoff": cutoff.isoformat()})
    db.commit()
    return {"deleted": deleted, "cutoff": serializers.iso(cutoff)}


# ---- river boundary and settings ------------------------------------------------

class BoundaryIn(BaseModel):
    name: str = Field(default="River Rwizi", max_length=120)
    points_text: str | None = Field(default=None, description="One 'lat, lng' per line, as copied from Google Maps")
    geojson: dict | None = None
    buffer_m: float = Field(default=100, gt=0, le=1000)
    half_width_m: float = Field(default=10, ge=0, le=500)
    source: str = Field(default="", max_length=160)
    validated: bool = False


@router.get("/boundary")
def get_boundary(_: User = Depends(require(rbac.SETTINGS, rbac.CASE_READ)), db: Session = Depends(get_db)):
    b = active_boundary(db)
    if b is None:
        return {"boundary": None}
    return {"boundary": {"id": b.id, "name": b.name, "points": b.points, "buffer_m": b.buffer_m,
                         "half_width_m": b.half_width_m, "source": b.source, "validated": b.validated,
                         "updated_at": serializers.iso(b.updated_at)}}


@router.put("/boundary")
def put_boundary(body: BoundaryIn, request: Request, actor: User = Depends(require(rbac.SETTINGS)),
                 db: Session = Depends(get_db)):
    try:
        if body.geojson:
            points = geo.points_from_geojson(body.geojson)
        elif body.points_text:
            points = geo.parse_points(body.points_text)
        else:
            raise ValueError("Paste the river coordinates or upload GeoJSON.")
    except (ValueError, KeyError, IndexError, TypeError) as exc:
        raise HTTPException(422, str(exc)) from exc
    for old in db.scalars(select(Boundary).where(Boundary.active.is_(True))):
        old.active = False
    boundary = Boundary(name=body.name, points=points, buffer_m=body.buffer_m, half_width_m=body.half_width_m,
                        source=body.source, validated=body.validated)
    db.add(boundary)
    db.flush()
    audit.record(db, "boundary.update", actor=actor, entity="boundary", entity_id=boundary.id, request=request,
                 detail={"points": len(points), "buffer_m": body.buffer_m, "validated": body.validated})
    db.commit()
    return get_boundary(actor, db)


class AISettingsIn(BaseModel):
    provider: str = Field(default="anthropic", pattern="^anthropic$")
    model: str = Field(min_length=1, max_length=120)
    api_key: str | None = Field(default=None, max_length=500)
    clear_api_key: bool = False


class SettingsIn(BaseModel):
    thresholds: dict[str, float] | None = None
    points_rules: dict[str, int] | None = None
    ai: AISettingsIn | None = None


@router.get("/settings")
def get_settings_(_: User = Depends(require(rbac.SETTINGS)), db: Session = Depends(get_db)):
    from ..config import get_settings
    s = get_settings()
    ai_config = settings_store.ai_config(db)
    return {"thresholds": settings_store.get(db, "thresholds"), "points_rules": settings_store.get(db, "points_rules"),
            "ai": {"provider": ai_config["provider"], "model": ai_config["model"],
                   "configured": bool(ai_config["api_key"])},
            "integrations": {"push": bool(s.fcm_service_account), "sms": bool(s.sms_provider and s.at_api_key),
                             "email": bool(s.smtp_host)}}


@router.put("/settings")
def put_settings(body: SettingsIn, request: Request, actor: User = Depends(require(rbac.SETTINGS)),
                 db: Session = Depends(get_db)):
    if body.thresholds:
        t = body.thresholds
        if not (0 <= t.get("review", 0.5) < t.get("auto_pass", 0.8) <= 1):
            raise HTTPException(422, "Thresholds must satisfy 0 <= review < auto_pass <= 1.")
        settings_store.put(db, "thresholds", t)
    if body.points_rules:
        if any(v < 0 for v in body.points_rules.values()):
            raise HTTPException(422, "Points cannot be negative.")
        settings_store.put(db, "points_rules", body.points_rules)
    if body.ai:
        current = settings_store.ai_config(db)
        if body.ai.clear_api_key:
            api_key = ""
        elif body.ai.api_key is None:
            api_key = current["api_key"]
        else:
            api_key = body.ai.api_key.strip()
        settings_store.put_ai(db, body.ai.provider, body.ai.model.strip(), api_key)
    detail = body.model_dump(exclude_none=True)
    if body.ai and "ai" in detail:
        detail["ai"].pop("api_key", None)
        detail["ai"]["api_key_updated"] = body.ai.api_key is not None or body.ai.clear_api_key
    audit.record(db, "settings.update", actor=actor, detail=detail, request=request)
    db.commit()
    return get_settings_(actor, db)


# ---- deployment ---------------------------------------------------------------

def _update_status() -> dict:
    from ..config import get_settings
    path = Path(get_settings().update_status_file)
    if not path.is_file():
        return {"status": "idle", "message": "No update has been run yet."}
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {"status": "unknown", "message": "The update status could not be read."}
    return value if isinstance(value, dict) else {"status": "unknown", "message": "Invalid update status."}


@router.get("/deployment")
def deployment_status(_: User = Depends(require(rbac.DEPLOY))):
    return _update_status()


@router.post("/deployment/update", status_code=202)
def start_deployment(request: Request, actor: User = Depends(require(rbac.DEPLOY)), db: Session = Depends(get_db)):
    from ..config import get_settings
    current = _update_status()
    if current.get("status") == "running":
        raise HTTPException(409, "An update is already running.")
    script = Path(get_settings().update_script)
    if not script.is_file() or not script.stat().st_mode & 0o111:
        raise HTTPException(503, "The server update script is not installed.")
    audit.record(db, "deployment.start", actor=actor, entity="deployment", detail={"script": str(script)}, request=request)
    db.commit()
    try:
        subprocess.Popen(
            [str(script)], cwd=str(script.parent), stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
        )
    except OSError as exc:
        raise HTTPException(503, "The server update could not be started.") from exc
    return {"status": "running", "message": "Update started. This page will show the result."}
