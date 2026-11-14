"""Case life cycle. All status changes go through `move` so the rules live in one place."""
from fastapi import HTTPException
from sqlalchemy.orm import Session

from .models import CaseEvent, Report, User
from .services import notify, rewards

STATUSES = ("submitted", "under_review", "accepted", "assigned", "field_verified", "resolved", "rejected")

TRANSITIONS: dict[str, set[str]] = {
    "submitted": {"under_review", "accepted", "rejected"},
    "under_review": {"accepted", "rejected"},
    "accepted": {"assigned", "resolved", "rejected"},
    "assigned": {"field_verified", "accepted"},
    "field_verified": {"resolved", "assigned"},
    "resolved": {"under_review"},
    "rejected": {"under_review"},
}


def add_event(db: Session, report: Report, type_: str, note: str = "", actor: User | None = None, public: bool = True) -> None:
    db.add(CaseEvent(report_id=report.id, type=type_, note=note, actor_id=actor.id if actor else None, public=public))


def move(db: Session, report: Report, to: str, *, actor: User | None, note: str = "", public: bool = True,
         points_rules: dict | None = None) -> None:
    if to not in TRANSITIONS.get(report.status, set()):
        raise HTTPException(409, f"A case that is '{report.status}' cannot become '{to}'.")
    report.status = to
    add_event(db, report, to, note, actor, public)
    rewards.settle(db, report, points_rules)
    notify.case_update(db, report)
