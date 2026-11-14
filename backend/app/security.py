"""Password hashing, tokens and request dependencies."""
import base64
import hashlib
import hmac
import os
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import Depends, HTTPException, Request
from sqlalchemy.orm import Session

from . import rbac
from .config import get_settings
from .db import get_db
from .models import User


def hash_password(password: str) -> str:
    s = get_settings()
    salt = os.urandom(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, s.password_iterations)
    return f"pbkdf2${s.password_iterations}${base64.b64encode(salt).decode()}${base64.b64encode(digest).decode()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        _, iterations, salt, digest = stored.split("$")
        check = hashlib.pbkdf2_hmac("sha256", password.encode(), base64.b64decode(salt), int(iterations))
        return hmac.compare_digest(check, base64.b64decode(digest))
    except (ValueError, TypeError):
        return False


def _token(user: User, kind: str, lifetime: timedelta) -> str:
    payload = {"sub": user.id, "role": user.role, "kind": kind, "exp": datetime.now(timezone.utc) + lifetime}
    return jwt.encode(payload, get_settings().secret_key, algorithm="HS256")


def issue_tokens(user: User) -> dict:
    s = get_settings()
    return {
        "access_token": _token(user, "access", timedelta(minutes=s.access_token_minutes)),
        "refresh_token": _token(user, "refresh", timedelta(days=s.refresh_token_days)),
        "token_type": "bearer",
    }


def decode_token(token: str, kind: str) -> dict:
    try:
        payload = jwt.decode(token, get_settings().secret_key, algorithms=["HS256"])
    except jwt.PyJWTError as exc:
        raise HTTPException(401, "Your session has expired. Sign in again.") from exc
    if payload.get("kind") != kind:
        raise HTTPException(401, "Wrong token type.")
    return payload


def optional_user(request: Request, db: Session = Depends(get_db)) -> User | None:
    """Reporting works without an account, so most reporter routes accept no token."""
    header = request.headers.get("authorization", "")
    if not header.lower().startswith("bearer "):
        return None
    payload = decode_token(header[7:], "access")
    user = db.get(User, payload["sub"])
    if user is None or not user.is_active:
        raise HTTPException(401, "This account is not active.")
    return user


def current_user(user: User | None = Depends(optional_user)) -> User:
    if user is None:
        raise HTTPException(401, "Sign in to continue.")
    return user


def require(*permissions: str):
    """Dependency factory: the user needs at least one of the given permissions."""

    def dependency(user: User = Depends(current_user)) -> User:
        if not any(rbac.can(user.role, p) for p in permissions):
            raise HTTPException(403, "Your role does not allow this action.")
        return user

    return dependency


def client_ip(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for")
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.client.host if request.client else ""
