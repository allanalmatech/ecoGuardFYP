"""Persistence models. One table per aggregate; JSON columns for small open-ended data."""
import uuid
from datetime import datetime, timezone

from sqlalchemy import JSON, Boolean, DateTime, Float, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .db import Base


def now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def new_id() -> str:
    return uuid.uuid4().hex


class User(Base):
    __tablename__ = "users"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    name: Mapped[str] = mapped_column(String(120))
    email: Mapped[str | None] = mapped_column(String(160), unique=True, index=True)
    phone: Mapped[str | None] = mapped_column(String(32), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    role: Mapped[str] = mapped_column(String(32), default="reporter", index=True)
    organisation: Mapped[str | None] = mapped_column(String(160))
    language: Mapped[str] = mapped_column(String(8), default="en")
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    # True once the person proved they hold the phone or e-mail (code sent to it).
    contact_verified: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)
    last_login_at: Mapped[datetime | None] = mapped_column(DateTime)


class Report(Base):
    """A community report. Once accepted it is worked as a case; same row, richer status."""
    __tablename__ = "reports"
    # The id is generated on the phone so offline retries are idempotent.
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    tracking_code: Mapped[str] = mapped_column(String(16), unique=True, index=True)
    reporter_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), index=True)
    contact_phone: Mapped[str | None] = mapped_column(String(32), index=True)
    contact_email: Mapped[str | None] = mapped_column(String(160), index=True)
    device_id: Mapped[str | None] = mapped_column(String(64), index=True)

    category_reported: Mapped[str | None] = mapped_column(String(32))
    category: Mapped[str] = mapped_column(String(32), default="other", index=True)
    description: Mapped[str] = mapped_column(Text, default="")
    lat: Mapped[float] = mapped_column(Float)
    lng: Mapped[float] = mapped_column(Float)
    accuracy_m: Mapped[float | None] = mapped_column(Float)
    captured_at: Mapped[datetime] = mapped_column(DateTime)
    received_at: Mapped[datetime] = mapped_column(DateTime, default=now, index=True)

    status: Mapped[str] = mapped_column(String(24), default="submitted", index=True)
    priority: Mapped[str] = mapped_column(String(12), default="normal")
    buffer_distance_m: Mapped[float | None] = mapped_column(Float)
    in_buffer: Mapped[bool | None] = mapped_column(Boolean)

    ai_status: Mapped[str] = mapped_column(String(16), default="pending")  # pending|done|unavailable|failed
    ai_category: Mapped[str | None] = mapped_column(String(32))
    ai_confidence: Mapped[float | None] = mapped_column(Float)
    ai_summary: Mapped[str | None] = mapped_column(Text)
    ai_flags: Mapped[list] = mapped_column(JSON, default=list)
    ai_provider: Mapped[str | None] = mapped_column(String(64))
    triage: Mapped[str] = mapped_column(String(16), default="human_review", index=True)
    triage_reasons: Mapped[list] = mapped_column(JSON, default=list)

    assigned_to: Mapped[str | None] = mapped_column(ForeignKey("users.id"), index=True)
    structure_status: Mapped[str] = mapped_column(String(16), default="unknown")  # unknown|historical|new
    resolution_note: Mapped[str | None] = mapped_column(Text)

    evidence: Mapped[list["Evidence"]] = relationship(back_populates="report", cascade="all, delete-orphan")
    events: Mapped[list["CaseEvent"]] = relationship(
        back_populates="report", cascade="all, delete-orphan", order_by="CaseEvent.at"
    )
    actions: Mapped[list["EnforcementAction"]] = relationship(cascade="all, delete-orphan")


class Evidence(Base):
    __tablename__ = "evidence"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    report_id: Mapped[str] = mapped_column(ForeignKey("reports.id"), index=True)
    kind: Mapped[str] = mapped_column(String(16))  # photo|voice|field_photo
    path: Mapped[str] = mapped_column(String(255))
    thumb_path: Mapped[str | None] = mapped_column(String(255))
    mime: Mapped[str] = mapped_column(String(64))
    size: Mapped[int] = mapped_column(Integer)
    sha256: Mapped[str] = mapped_column(String(64))
    client_sha256: Mapped[str | None] = mapped_column(String(64))
    uploaded_by: Mapped[str | None] = mapped_column(String(32))
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)
    report: Mapped[Report] = relationship(back_populates="evidence")


class CaseEvent(Base):
    __tablename__ = "case_events"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    report_id: Mapped[str] = mapped_column(ForeignKey("reports.id"), index=True)
    actor_id: Mapped[str | None] = mapped_column(String(32))
    type: Mapped[str] = mapped_column(String(32))
    note: Mapped[str] = mapped_column(Text, default="")
    public: Mapped[bool] = mapped_column(Boolean, default=True)  # visible to the reporter
    at: Mapped[datetime] = mapped_column(DateTime, default=now)
    report: Mapped[Report] = relationship(back_populates="events")


class EnforcementAction(Base):
    __tablename__ = "enforcement_actions"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    report_id: Mapped[str] = mapped_column(ForeignKey("reports.id"), index=True)
    kind: Mapped[str] = mapped_column(String(24))  # warning|arrest|fine|court|restoration_order
    note: Mapped[str] = mapped_column(Text, default="")
    amount_ugx: Mapped[int | None] = mapped_column(Integer)
    actor_id: Mapped[str] = mapped_column(String(32))
    at: Mapped[datetime] = mapped_column(DateTime, default=now)


class PointsEntry(Base):
    __tablename__ = "points_ledger"
    __table_args__ = (UniqueConstraint("user_id", "report_id", "reason", name="uq_points_once"),)
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    delta: Mapped[int] = mapped_column(Integer)
    reason: Mapped[str] = mapped_column(String(48))
    report_id: Mapped[str | None] = mapped_column(String(36))
    at: Mapped[datetime] = mapped_column(DateTime, default=now)


class Reward(Base):
    __tablename__ = "rewards"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    title: Mapped[str] = mapped_column(String(120))
    description: Mapped[str] = mapped_column(Text, default="")
    kind: Mapped[str] = mapped_column(String(16))  # voucher|green_tech
    partner: Mapped[str] = mapped_column(String(120), default="")
    cost_points: Mapped[int] = mapped_column(Integer)
    stock: Mapped[int] = mapped_column(Integer, default=0)
    active: Mapped[bool] = mapped_column(Boolean, default=True)


class Redemption(Base):
    __tablename__ = "redemptions"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    reward_id: Mapped[str] = mapped_column(ForeignKey("rewards.id"))
    points: Mapped[int] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String(16), default="pending")  # pending|approved|rejected
    code: Mapped[str | None] = mapped_column(String(24))
    at: Mapped[datetime] = mapped_column(DateTime, default=now)
    decided_at: Mapped[datetime | None] = mapped_column(DateTime)


class Message(Base):
    """Inbox item: a broadcast from an admin or an automatic case update for one user."""
    __tablename__ = "messages"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    kind: Mapped[str] = mapped_column(String(16), default="news")  # news|alert|update|case
    title: Mapped[str] = mapped_column(String(160))
    body: Mapped[str] = mapped_column(Text)
    audience: Mapped[str] = mapped_column(String(16), default="all")  # all|reporters|staff|user
    user_id: Mapped[str | None] = mapped_column(String(32), index=True)
    report_id: Mapped[str | None] = mapped_column(String(36))
    created_by: Mapped[str | None] = mapped_column(String(32))
    at: Mapped[datetime] = mapped_column(DateTime, default=now, index=True)


class Ad(Base):
    __tablename__ = "ads"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    sponsor: Mapped[str] = mapped_column(String(120))
    title: Mapped[str] = mapped_column(String(120))
    body: Mapped[str] = mapped_column(Text, default="")
    cta_label: Mapped[str] = mapped_column(String(40), default="")
    cta_url: Mapped[str] = mapped_column(String(255), default="")
    placement: Mapped[str] = mapped_column(String(16), default="home")  # home|wallet|inbox
    starts_at: Mapped[datetime] = mapped_column(DateTime, default=now)
    ends_at: Mapped[datetime | None] = mapped_column(DateTime)
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    fee_ugx: Mapped[int] = mapped_column(Integer, default=0)
    impressions: Mapped[int] = mapped_column(Integer, default=0)
    clicks: Mapped[int] = mapped_column(Integer, default=0)


class AuditLog(Base):
    """Append-only trail. Each row carries a hash of the previous row (tamper evidence)."""
    __tablename__ = "audit_logs"
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    at: Mapped[datetime] = mapped_column(DateTime, default=now, index=True)
    actor_id: Mapped[str | None] = mapped_column(String(32), index=True)
    actor_label: Mapped[str] = mapped_column(String(160), default="anonymous")
    role: Mapped[str] = mapped_column(String(32), default="guest")
    action: Mapped[str] = mapped_column(String(64), index=True)
    entity: Mapped[str] = mapped_column(String(32), default="")
    entity_id: Mapped[str] = mapped_column(String(64), default="")
    detail: Mapped[dict] = mapped_column(JSON, default=dict)
    ip: Mapped[str] = mapped_column(String(64), default="")
    prev_hash: Mapped[str] = mapped_column(String(64), default="")
    hash: Mapped[str] = mapped_column(String(64), default="")


class Boundary(Base):
    __tablename__ = "boundaries"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    name: Mapped[str] = mapped_column(String(120))
    points: Mapped[list] = mapped_column(JSON)  # [[lat, lng], ...] river line
    buffer_m: Mapped[float] = mapped_column(Float, default=100.0)
    half_width_m: Mapped[float] = mapped_column(Float, default=10.0)  # line to highest water mark
    source: Mapped[str] = mapped_column(String(160), default="")
    validated: Mapped[bool] = mapped_column(Boolean, default=False)
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=now)


class Setting(Base):
    __tablename__ = "settings"
    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    value: Mapped[dict] = mapped_column(JSON)


class VerificationCode(Base):
    """A one-time code sent by SMS or e-mail. Only its hash is stored."""
    __tablename__ = "verification_codes"
    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    identifier: Mapped[str] = mapped_column(String(160), index=True)
    purpose: Mapped[str] = mapped_column(String(12))  # verify | reset
    code_hash: Mapped[str] = mapped_column(String(64))
    expires_at: Mapped[datetime] = mapped_column(DateTime)
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    used: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)


class DeviceToken(Base):
    __tablename__ = "device_tokens"
    token: Mapped[str] = mapped_column(String(255), primary_key=True)
    device_id: Mapped[str] = mapped_column(String(64), index=True)
    user_id: Mapped[str | None] = mapped_column(String(32), index=True)
    platform: Mapped[str] = mapped_column(String(16), default="android")
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=now)
