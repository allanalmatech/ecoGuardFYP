"""Shapes sent to clients. Reporter identity never leaves through the staff views."""
from datetime import datetime

from .models import Ad, AuditLog, Evidence, Message, Redemption, Report, Reward, User
from . import rbac


def iso(value: datetime | None) -> str | None:
    return value.isoformat(timespec="seconds") + "Z" if value else None


def user(u: User) -> dict:
    return {
        "id": u.id, "name": u.name, "email": u.email, "phone": u.phone, "role": u.role,
        "role_label": rbac.ROLE_LABELS.get(u.role, u.role), "organisation": u.organisation,
        "language": u.language, "is_active": u.is_active, "contact_verified": u.contact_verified, "created_at": iso(u.created_at),
        "last_login_at": iso(u.last_login_at), "permissions": sorted(rbac.permissions_for(u.role)),
    }


def evidence(e: Evidence) -> dict:
    return {
        "id": e.id, "kind": e.kind, "mime": e.mime, "size": e.size, "sha256": e.sha256,
        "captured_hash_matches": None if not e.client_sha256 else e.client_sha256 == e.sha256,
        "created_at": iso(e.created_at), "url": f"/api/v1/media/{e.id}",
        "thumb_url": f"/api/v1/media/{e.id}?thumb=1" if e.thumb_path else None,
    }


def report_public(r: Report, points: int = 0) -> dict:
    """What the reporter (or anyone holding the tracking code) may see."""
    return {
        "id": r.id, "tracking_code": r.tracking_code, "status": r.status, "category": r.category,
        "description": r.description, "captured_at": iso(r.captured_at), "received_at": iso(r.received_at),
        "in_buffer": r.in_buffer, "ai_status": r.ai_status, "ai_category": r.ai_category,
        "ai_confidence": r.ai_confidence, "points": points,
        "timeline": [{"type": e.type, "note": e.note, "at": iso(e.at)} for e in r.events if e.public],
    }


def reporter_kind(r: Report) -> str:
    if r.reporter_id:
        return "registered"
    return "contact" if (r.contact_phone or r.contact_email) else "anonymous"


def case_row(r: Report) -> dict:
    photo = next((e for e in r.evidence if e.kind == "photo"), None)
    return {
        "id": r.id, "tracking_code": r.tracking_code, "status": r.status, "priority": r.priority,
        "category": r.category, "category_reported": r.category_reported, "lat": r.lat, "lng": r.lng,
        "captured_at": iso(r.captured_at), "received_at": iso(r.received_at),
        "in_buffer": r.in_buffer, "buffer_distance_m": r.buffer_distance_m,
        "ai_status": r.ai_status, "ai_category": r.ai_category, "ai_confidence": r.ai_confidence,
        "triage": r.triage, "triage_reasons": r.triage_reasons, "assigned_to": r.assigned_to,
        "reporter": reporter_kind(r), "thumb_url": f"/api/v1/media/{photo.id}?thumb=1" if photo else None,
    }


def case_detail(r: Report, names: dict[str, str]) -> dict:
    return {
        **case_row(r),
        "description": r.description, "accuracy_m": r.accuracy_m, "ai_summary": r.ai_summary,
        "ai_flags": r.ai_flags, "ai_provider": r.ai_provider, "structure_status": r.structure_status,
        "resolution_note": r.resolution_note, "assigned_to_name": names.get(r.assigned_to or ""),
        "evidence": [evidence(e) for e in r.evidence],
        "timeline": [{"type": e.type, "note": e.note, "at": iso(e.at), "public": e.public,
                      "actor": names.get(e.actor_id or "", "System" if not e.actor_id else "Officer")} for e in r.events],
        "actions": [{"id": a.id, "kind": a.kind, "note": a.note, "amount_ugx": a.amount_ugx, "at": iso(a.at),
                     "actor": names.get(a.actor_id, "Officer")} for a in r.actions],
    }


def message(m: Message) -> dict:
    return {"id": m.id, "kind": m.kind, "title": m.title, "body": m.body, "audience": m.audience,
            "report_id": m.report_id, "at": iso(m.at)}


def ad(a: Ad, admin: bool = False) -> dict:
    base = {"id": a.id, "sponsor": a.sponsor, "title": a.title, "body": a.body, "cta_label": a.cta_label,
            "cta_url": a.cta_url, "placement": a.placement}
    if admin:
        base |= {"starts_at": iso(a.starts_at), "ends_at": iso(a.ends_at), "active": a.active,
                 "fee_ugx": a.fee_ugx, "impressions": a.impressions, "clicks": a.clicks}
    return base


def reward(r: Reward) -> dict:
    return {"id": r.id, "title": r.title, "description": r.description, "kind": r.kind, "partner": r.partner,
            "cost_points": r.cost_points, "stock": r.stock, "active": r.active}


def redemption(x: Redemption, reward_title: str = "", user_name: str = "") -> dict:
    return {"id": x.id, "reward_id": x.reward_id, "reward_title": reward_title, "user_name": user_name,
            "points": x.points, "status": x.status, "code": x.code, "at": iso(x.at), "decided_at": iso(x.decided_at)}


def audit(a: AuditLog) -> dict:
    return {"id": a.id, "at": iso(a.at), "actor_id": a.actor_id, "actor": a.actor_label, "role": a.role,
            "action": a.action, "entity": a.entity, "entity_id": a.entity_id, "detail": a.detail, "ip": a.ip,
            "hash": a.hash[:12]}
