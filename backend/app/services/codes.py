"""One-time codes that prove someone holds a phone number or e-mail address.

Used for two things: verifying the contact on a new account (which is what lets
earlier contact-only reports be attached to it) and resetting a forgotten password.
"""
import hashlib
import hmac
import secrets
from datetime import timedelta

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..config import get_settings
from ..models import VerificationCode, now
from . import outbound

MAX_ATTEMPTS = 5
RESEND_SECONDS = 60


def _hash(identifier: str, code: str) -> str:
    key = get_settings().secret_key.encode()
    return hmac.new(key, f"{identifier}:{code}".encode(), hashlib.sha256).hexdigest()


def mask(identifier: str) -> str:
    """'+256772123456' -> '+2567*****456', 'kato@example.org' -> 'k***@example.org'."""
    if "@" in identifier:
        name, _, domain = identifier.partition("@")
        return f"{name[:1]}***@{domain}"
    return identifier[:5] + "*" * max(0, len(identifier) - 8) + identifier[-3:]


def issue(db: Session, identifier: str, purpose: str) -> dict:
    """Creates and sends a code. Returns what the client may show.

    Outside production, when no SMS or e-mail provider is configured, the code is
    returned as `dev_code` so the flow can be demonstrated without one.
    """
    s = get_settings()
    latest = db.scalars(select(VerificationCode).where(
        VerificationCode.identifier == identifier, VerificationCode.purpose == purpose)
        .order_by(VerificationCode.created_at.desc())).first()
    if latest and (now() - latest.created_at).total_seconds() < RESEND_SECONDS:
        raise HTTPException(429, "A code was just sent. Wait a minute before asking for another.")
    # Only the newest code is valid.
    for old in db.scalars(select(VerificationCode).where(
            VerificationCode.identifier == identifier, VerificationCode.purpose == purpose,
            VerificationCode.used.is_(False))):
        old.used = True
    code = f"{secrets.randbelow(1_000_000):06d}"
    db.add(VerificationCode(identifier=identifier, purpose=purpose, code_hash=_hash(identifier, code),
                            expires_at=now() + timedelta(minutes=s.code_minutes)))
    sender = outbound.email() if "@" in identifier else outbound.sms()
    text = f"Your EcoGuard code is {code}. It works for {s.code_minutes} minutes. Do not share it."
    delivered = sender.send(identifier, text)
    result = {"sent_to": mask(identifier), "delivered": delivered, "expires_in_minutes": s.code_minutes}
    if not sender.live and s.env != "production":
        result["dev_code"] = code
    return result


def check(db: Session, identifier: str, purpose: str, code: str) -> None:
    """Raises unless the code is right. A code works once and allows five tries."""
    row = db.scalars(select(VerificationCode).where(
        VerificationCode.identifier == identifier, VerificationCode.purpose == purpose,
        VerificationCode.used.is_(False)).order_by(VerificationCode.created_at.desc())).first()
    if row is None or row.expires_at < now():
        raise HTTPException(400, "That code has expired. Ask for a new one.")
    if row.attempts >= MAX_ATTEMPTS:
        row.used = True
        db.commit()
        raise HTTPException(400, "Too many wrong tries. Ask for a new code.")
    if not hmac.compare_digest(row.code_hash, _hash(identifier, code.strip())):
        row.attempts += 1
        db.commit()
        raise HTTPException(400, "That code is not right. Check it and try again.")
    row.used = True
