"""Points. Each (user, report, reason) pays once, so replays and re-linking are safe."""
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..models import PointsEntry, Report

DEFAULT_RULES = {"report_received": 5, "report_accepted": 20, "report_verified": 50, "report_resolved": 25}

# Which milestones a report has passed, by status.
_MILESTONES = {
    "submitted": ["report_received"],
    "under_review": ["report_received"],
    "accepted": ["report_received", "report_accepted"],
    "assigned": ["report_received", "report_accepted"],
    "field_verified": ["report_received", "report_accepted", "report_verified"],
    "resolved": ["report_received", "report_accepted", "report_verified", "report_resolved"],
    "rejected": [],
}


def balance(db: Session, user_id: str) -> int:
    return db.scalar(select(func.coalesce(func.sum(PointsEntry.delta), 0)).where(PointsEntry.user_id == user_id)) or 0


def settle(db: Session, report: Report, rules: dict | None = None) -> int:
    """Pays any milestone the report has reached and not yet paid. Returns points added."""
    if not report.reporter_id:
        return 0
    rules = {**DEFAULT_RULES, **(rules or {})}
    db.flush()  # make entries added earlier in this transaction visible
    paid = set(db.scalars(select(PointsEntry.reason).where(
        PointsEntry.user_id == report.reporter_id, PointsEntry.report_id == report.id)))
    added = 0
    for reason in _MILESTONES.get(report.status, []):
        if reason not in paid and rules.get(reason, 0) > 0:
            db.add(PointsEntry(user_id=report.reporter_id, report_id=report.id, reason=reason, delta=rules[reason]))
            added += rules[reason]
    db.flush()
    return added
