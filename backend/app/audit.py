"""Audit trail. Every state-changing action calls `record`; rows are hash-chained."""
import hashlib
import json

from fastapi import Request
from sqlalchemy import select
from sqlalchemy.orm import Session

from .models import AuditLog, User, now
from .security import client_ip


def _digest(prev: str, row: AuditLog) -> str:
    body = json.dumps(
        [prev, row.at.isoformat(), row.actor_id, row.action, row.entity, row.entity_id, row.detail],
        sort_keys=True, default=str,
    )
    return hashlib.sha256(body.encode()).hexdigest()


def record(db: Session, action: str, *, actor: User | None = None, entity: str = "", entity_id: str = "",
           detail: dict | None = None, request: Request | None = None, actor_label: str | None = None) -> AuditLog:
    last = db.scalars(select(AuditLog).order_by(AuditLog.id.desc()).limit(1)).first()
    row = AuditLog(
        at=now(),
        actor_id=actor.id if actor else None,
        actor_label=actor_label or (actor.name if actor else "anonymous"),
        role=actor.role if actor else "guest",
        action=action, entity=entity, entity_id=entity_id, detail=detail or {},
        ip=client_ip(request) if request else "",
        prev_hash=last.hash if last else "",
    )
    row.hash = _digest(row.prev_hash, row)
    db.add(row)
    return row


def verify_chain(db: Session) -> dict:
    """Walk the trail and confirm no retained row was edited after it was written."""
    rows = db.scalars(select(AuditLog).order_by(AuditLog.id)).all()
    broken = [r.id for r in rows if r.hash != _digest(r.prev_hash, r)]
    # Rows also have to link to the row before them (the oldest retained row is exempt after a purge).
    broken += [b.id for a, b in zip(rows, rows[1:]) if b.prev_hash != a.hash and b.id not in broken]
    return {"rows": len(rows), "intact": not broken, "broken_ids": broken[:20]}
