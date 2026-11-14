"""One sign-in for every kind of user. Reporters may also stay signed out."""
import re

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, Field
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from .. import audit, serializers, settings_store
from ..db import get_db
from ..models import Report, User, now
from ..security import current_user, decode_token, hash_password, issue_tokens, verify_password
from ..services import codes, rewards

router = APIRouter(prefix="/auth", tags=["auth"])


def normalise_phone(raw: str | None) -> str | None:
    """Stores Ugandan numbers as +2567XXXXXXXX so 0772..., 772... and +256772... all match."""
    if not raw:
        return None
    digits = re.sub(r"[^\d+]", "", raw)
    if digits.startswith("0") and len(digits) == 10:
        digits = "+256" + digits[1:]
    elif digits.startswith("256"):
        digits = "+" + digits
    elif len(digits) == 9 and digits[0] == "7":
        digits = "+256" + digits
    return digits if re.fullmatch(r"\+\d{9,15}", digits) else None


def normalise_email(raw: str | None) -> str | None:
    email = (raw or "").strip().lower()
    return email if re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email) else None


def find_by_identifier(db: Session, identifier: str) -> User | None:
    email, phone = normalise_email(identifier), normalise_phone(identifier)
    clauses = [c for c in (User.email == email if email else None, User.phone == phone if phone else None) if c is not None]
    return db.scalars(select(User).where(or_(*clauses))).first() if clauses else None


def claim_reports(db: Session, user: User, codes_: list[str], device_id: str | None) -> int:
    """Attaches earlier anonymous reports to this account and pays the points they earned.

    Two kinds of proof are accepted:
    - the phone presents the tracking code of a report it sent itself (device proof), or
    - the report carries a phone number or e-mail that this account has verified with a
      code. Without that check anyone could type someone else's number and take their reports.
    """
    clauses = []
    if user.contact_verified:
        if user.phone:
            clauses.append(Report.contact_phone == user.phone)
        if user.email:
            clauses.append(Report.contact_email == user.email)
    if codes_ and device_id:
        clauses.append((Report.tracking_code.in_(codes_[:200])) & (Report.device_id == device_id))
    if not clauses:
        return 0
    rules = settings_store.get(db, "points_rules")
    found = db.scalars(select(Report).where(Report.reporter_id.is_(None), or_(*clauses))).all()
    for report in found:
        report.reporter_id = user.id
        rewards.settle(db, report, rules)
    return len(found)


class RegisterIn(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    identifier: str = Field(description="Phone number or e-mail address")
    password: str = Field(min_length=6, max_length=128)
    language: str = "en"
    claim_codes: list[str] = []
    device_id: str | None = None


class LoginIn(BaseModel):
    identifier: str
    password: str
    claim_codes: list[str] = []
    device_id: str | None = None


class RefreshIn(BaseModel):
    refresh_token: str


def _session(db: Session, user: User, claimed: int) -> dict:
    return {**issue_tokens(user), "user": serializers.user(user), "claimed_reports": claimed,
            "points": rewards.balance(db, user.id)}


@router.post("/register", status_code=201)
def register(body: RegisterIn, request: Request, db: Session = Depends(get_db)):
    email, phone = normalise_email(body.identifier), normalise_phone(body.identifier)
    if not email and not phone:
        raise HTTPException(422, "Enter a valid phone number or e-mail address.")
    if find_by_identifier(db, body.identifier):
        raise HTTPException(409, "An account with these details already exists. Sign in instead.")
    user = User(name=body.name.strip(), email=email, phone=phone, password_hash=hash_password(body.password),
                role="reporter", language=body.language, last_login_at=now())
    db.add(user)
    db.flush()
    claimed = claim_reports(db, user, body.claim_codes, body.device_id)
    audit.record(db, "auth.register", actor=user, entity="user", entity_id=user.id,
                 detail={"claimed_reports": claimed}, request=request)
    db.commit()
    return _session(db, user, claimed)


@router.post("/login")
def login(body: LoginIn, request: Request, db: Session = Depends(get_db)):
    user = find_by_identifier(db, body.identifier)
    if user is None or not verify_password(body.password, user.password_hash):
        audit.record(db, "auth.login_failed", detail={"identifier": body.identifier[:60]}, request=request)
        db.commit()
        raise HTTPException(401, "Those details do not match an account.")
    if not user.is_active:
        raise HTTPException(403, "This account has been switched off. Contact an administrator.")
    user.last_login_at = now()
    claimed = claim_reports(db, user, body.claim_codes, body.device_id) if user.role == "reporter" else 0
    audit.record(db, "auth.login", actor=user, entity="user", entity_id=user.id, request=request)
    db.commit()
    return _session(db, user, claimed)


@router.post("/refresh")
def refresh(body: RefreshIn, db: Session = Depends(get_db)):
    payload = decode_token(body.refresh_token, "refresh")
    user = db.get(User, payload["sub"])
    if user is None or not user.is_active:
        raise HTTPException(401, "Sign in again.")
    return issue_tokens(user)


@router.get("/me")
def me(user: User = Depends(current_user), db: Session = Depends(get_db)):
    return {"user": serializers.user(user), "points": rewards.balance(db, user.id)}


# ---- proving a phone number or e-mail ------------------------------------------

class CodeIn(BaseModel):
    code: str = Field(min_length=4, max_length=8)
    claim_codes: list[str] = []
    device_id: str | None = None


def _contact(user: User) -> str:
    contact = user.phone or user.email
    if not contact:
        raise HTTPException(400, "This account has no phone number or e-mail.")
    return contact


@router.post("/verify/request")
def request_verification(request: Request, user: User = Depends(current_user), db: Session = Depends(get_db)):
    """Sends a code to the account's own phone number (SMS) or e-mail address."""
    if user.contact_verified:
        return {"already_verified": True}
    result = codes.issue(db, _contact(user), "verify")
    audit.record(db, "auth.verify_requested", actor=user, entity="user", entity_id=user.id, request=request)
    db.commit()
    return result


@router.post("/verify/confirm")
def confirm_verification(body: CodeIn, request: Request, user: User = Depends(current_user),
                         db: Session = Depends(get_db)):
    """Marks the contact as verified and attaches any earlier reports that carry it."""
    if not user.contact_verified:
        codes.check(db, _contact(user), "verify", body.code)
        user.contact_verified = True
    claimed = claim_reports(db, user, body.claim_codes, body.device_id) if user.role == "reporter" else 0
    audit.record(db, "auth.verified", actor=user, entity="user", entity_id=user.id,
                 detail={"claimed_reports": claimed}, request=request)
    db.commit()
    return {"user": serializers.user(user), "claimed_reports": claimed, "points": rewards.balance(db, user.id)}


# ---- forgotten password ---------------------------------------------------------

class ForgotIn(BaseModel):
    identifier: str


class ResetIn(BaseModel):
    identifier: str
    code: str = Field(min_length=4, max_length=8)
    new_password: str = Field(min_length=6, max_length=128)


@router.post("/password/forgot")
def forgot_password(body: ForgotIn, request: Request, db: Session = Depends(get_db)):
    """Always answers the same way, so nobody can use this to find out who has an account."""
    user = find_by_identifier(db, body.identifier)
    result: dict = {"sent": True}
    if user is not None and user.is_active:
        result |= codes.issue(db, _contact(user), "reset")
        audit.record(db, "auth.reset_requested", actor=user, entity="user", entity_id=user.id, request=request)
        db.commit()
    return result


@router.post("/password/reset")
def reset_password(body: ResetIn, request: Request, db: Session = Depends(get_db)):
    user = find_by_identifier(db, body.identifier)
    if user is None or not user.is_active:
        raise HTTPException(400, "That code has expired. Ask for a new one.")
    codes.check(db, _contact(user), "reset", body.code)
    user.password_hash = hash_password(body.new_password)
    # Receiving the code also proves the person holds the phone or e-mail.
    user.contact_verified = True
    audit.record(db, "auth.password_reset", actor=user, entity="user", entity_id=user.id, request=request)
    db.commit()
    return {"reset": True}
