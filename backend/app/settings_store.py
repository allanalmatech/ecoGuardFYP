"""Admin-editable settings kept in the database, with code defaults."""
import base64
import hashlib

from cryptography.fernet import Fernet, InvalidToken
from sqlalchemy.orm import Session

from .config import get_settings
from .models import Setting
from .services.rewards import DEFAULT_RULES
from .services.triage import DEFAULT_THRESHOLDS

DEFAULTS = {"thresholds": DEFAULT_THRESHOLDS, "points_rules": DEFAULT_RULES}


def _cipher() -> Fernet:
    key = base64.urlsafe_b64encode(hashlib.sha256(get_settings().secret_key.encode()).digest())
    return Fernet(key)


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


def ai_config(db: Session) -> dict:
    """Return AI settings, preferring the encrypted administrator value."""
    defaults = {"provider": get_settings().ai_provider, "model": get_settings().ai_model,
                "api_key": get_settings().ai_api_key}
    row = db.get(Setting, "ai")
    if not row:
        return defaults
    value = {**defaults, **row.value}
    encrypted = value.pop("api_key_enc", "")
    if encrypted:
        try:
            value["api_key"] = _cipher().decrypt(encrypted.encode()).decode()
        except (InvalidToken, ValueError):
            value["api_key"] = ""
    return value


def put_ai(db: Session, provider: str, model: str, api_key: str) -> dict:
    """Store the provider configuration without keeping the API key in plaintext."""
    put(db, "ai", {"provider": provider, "model": model,
                    "api_key_enc": _cipher().encrypt(api_key.encode()).decode() if api_key else ""})
    return {"provider": provider, "model": model, "configured": bool(api_key)}
