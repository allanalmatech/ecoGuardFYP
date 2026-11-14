"""Admin-editable settings kept in the database, with code defaults."""
from sqlalchemy.orm import Session

from .models import Setting
from .services.rewards import DEFAULT_RULES
from .services.triage import DEFAULT_THRESHOLDS

DEFAULTS = {"thresholds": DEFAULT_THRESHOLDS, "points_rules": DEFAULT_RULES}


def get(db: Session, key: str) -> dict:
    row = db.get(Setting, key)
    return {**DEFAULTS.get(key, {}), **(row.value if row else {})}


def put(db: Session, key: str, value: dict) -> dict:
    row = db.get(Setting, key)
    if row:
        row.value = value
    else:
        db.add(Setting(key=key, value=value))
    return value
