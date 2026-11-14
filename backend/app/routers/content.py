"""What the phone needs to stay useful: one small bootstrap call, the inbox, wallet and adverts."""
import hashlib
import json
import secrets
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, Request, Response
from pydantic import BaseModel, Field
from sqlalchemy import and_, or_, select
from sqlalchemy.orm import Session

from .. import audit, rbac, serializers, settings_store
from ..db import get_db
from ..models import Ad, DeviceToken, Message, PointsEntry, Redemption, Reward, User, now
from ..security import optional_user, require
from ..services import ai, rewards
from .reports import active_boundary

router = APIRouter(tags=["content"])


def _active_ads(db: Session) -> list[Ad]:
    t = now()
    return list(db.scalars(select(Ad).where(Ad.active.is_(True), Ad.starts_at <= t,
                                            or_(Ad.ends_at.is_(None), Ad.ends_at >= t))))


def _inbox(db: Session, user: User | None, since: datetime | None) -> list[Message]:
    audiences = ["all"]
    if user is None or user.role == "reporter":
        audiences.append("reporters")
    else:
        audiences.append("staff")
    clause = Message.audience.in_(audiences)
    if user is not None:
        clause = or_(clause, and_(Message.audience == "user", Message.user_id == user.id))
    query = select(Message).where(clause)
    if since:
        query = query.where(Message.at > since)
    return list(db.scalars(query.order_by(Message.at.desc()).limit(50)))


def _parse_since(since: str | None) -> datetime | None:
    if not since:
        return None
    try:
        return datetime.fromisoformat(since.replace("Z", "")).replace(tzinfo=None)
    except ValueError as exc:
        raise HTTPException(422, "Bad 'since' timestamp.") from exc


@router.get("/bootstrap")
def bootstrap(request: Request, response: Response, since: str | None = None,
              user: User | None = Depends(optional_user), db: Session = Depends(get_db)):
    """Everything the app caches for offline use, in one request. Honours If-None-Match
    so an unchanged payload costs a few bytes on a metered connection."""
    boundary = active_boundary(db)
    body = {
        "categories": [k for k in ai.CATEGORIES if k != "none"],
        "boundary": None if boundary is None else {
            "name": boundary.name, "points": boundary.points, "buffer_m": boundary.buffer_m,
            "half_width_m": boundary.half_width_m, "validated": boundary.validated,
            "version": serializers.iso(boundary.updated_at)},
        "ads": [serializers.ad(a) for a in _active_ads(db)],
        "points_rules": settings_store.get(db, "points_rules"),
        "messages": [serializers.message(m) for m in _inbox(db, user, _parse_since(since))],
    }
    etag = '"' + hashlib.sha256(json.dumps(body, sort_keys=True).encode()).hexdigest()[:20] + '"'
    if request.headers.get("if-none-match") == etag:
        return Response(status_code=304, headers={"ETag": etag})
    response.headers["ETag"] = etag
    return {**body, "server_time": serializers.iso(now())}


@router.get("/messages")
def messages(since: str | None = None, user: User | None = Depends(optional_user), db: Session = Depends(get_db)):
    return {"messages": [serializers.message(m) for m in _inbox(db, user, _parse_since(since))]}


class AdEventIn(BaseModel):
    type: str = Field(pattern="^(impression|click)$")


@router.post("/ads/{ad_id}/event", status_code=204)
def ad_event(ad_id: str, body: AdEventIn, db: Session = Depends(get_db)):
    ad = db.get(Ad, ad_id)
    if ad is not None:
        if body.type == "click":
            ad.clicks += 1
        else:
            ad.impressions += 1
        db.commit()
    return Response(status_code=204)


class DeviceIn(BaseModel):
    token: str = Field(min_length=8, max_length=255)
    device_id: str = Field(max_length=64)
    platform: str = "android"


@router.post("/devices", status_code=204)
def register_device(body: DeviceIn, user: User | None = Depends(optional_user), db: Session = Depends(get_db)):
    row = db.get(DeviceToken, body.token) or DeviceToken(token=body.token, device_id=body.device_id)
    row.user_id, row.platform, row.updated_at = (user.id if user else None), body.platform, now()
    db.merge(row)
    db.commit()
    return Response(status_code=204)


@router.get("/wallet")
def wallet(user: User = Depends(require(rbac.WALLET)), db: Session = Depends(get_db)):
    entries = db.scalars(select(PointsEntry).where(PointsEntry.user_id == user.id)
                         .order_by(PointsEntry.at.desc()).limit(100)).all()
    redemptions = db.scalars(select(Redemption).where(Redemption.user_id == user.id).order_by(Redemption.at.desc())).all()
    titles = {r.id: r.title for r in db.scalars(select(Reward))}
    return {
        "balance": rewards.balance(db, user.id),
        "entries": [{"id": e.id, "delta": e.delta, "reason": e.reason, "report_id": e.report_id,
                     "at": serializers.iso(e.at)} for e in entries],
        "redemptions": [serializers.redemption(x, titles.get(x.reward_id, "")) for x in redemptions],
    }


@router.get("/rewards")
def list_rewards(db: Session = Depends(get_db)):
    rows = db.scalars(select(Reward).where(Reward.active.is_(True)).order_by(Reward.cost_points)).all()
    return {"rewards": [serializers.reward(r) for r in rows]}


@router.post("/rewards/{reward_id}/redeem", status_code=201)
def redeem(reward_id: str, request: Request, user: User = Depends(require(rbac.WALLET)), db: Session = Depends(get_db)):
    """Points are held the moment the request is made; a rejected request refunds them."""
    reward = db.get(Reward, reward_id)
    if reward is None or not reward.active:
        raise HTTPException(404, "This reward is no longer offered.")
    if reward.stock <= 0:
        raise HTTPException(409, "This reward is out of stock.")
    if rewards.balance(db, user.id) < reward.cost_points:
        raise HTTPException(409, "You do not have enough points yet.")
    reward.stock -= 1
    item = Redemption(user_id=user.id, reward_id=reward.id, points=reward.cost_points)
    db.add(item)
    db.flush()
    db.add(PointsEntry(user_id=user.id, delta=-reward.cost_points, reason="redeemed", report_id=f"rd:{item.id}"))
    audit.record(db, "reward.redeem", actor=user, entity="redemption", entity_id=item.id,
                 detail={"reward": reward.title, "points": reward.cost_points}, request=request)
    db.commit()
    return {"redemption": serializers.redemption(item, reward.title), "balance": rewards.balance(db, user.id)}


def voucher_code() -> str:
    return "ECO-" + secrets.token_hex(4).upper()
