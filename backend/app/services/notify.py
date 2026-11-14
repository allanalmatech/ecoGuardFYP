"""Inbox messages and device push.

Every notice is first written to the inbox table; the phone pulls it on sync, so
delivery never depends on a push provider. On top of that, each new inbox row is
pushed to the right phones through Firebase Cloud Messaging when a service
account is configured, which makes the phone show it straight away.

Push is wired at the database session: any `Message` committed anywhere in the
code base is pushed, so no caller has to remember to do it.
"""
import json
import logging
import threading
import time
from typing import Protocol

import httpx
import jwt
from sqlalchemy import event, select
from sqlalchemy.orm import Session

from ..config import get_settings
from ..db import SessionLocal
from ..models import DeviceToken, Message, Report, User

log = logging.getLogger("ecoguard.push")


class PushGateway(Protocol):
    live: bool        # False: nothing is sent
    background: bool  # True: send on a worker thread so requests are not held up

    def send(self, tokens: list[str], title: str, body: str) -> list[str]:
        """Delivers to each token. Returns the tokens that are no longer valid."""
        ...


class NoPush:
    live = False
    background = False

    def send(self, tokens: list[str], title: str, body: str) -> list[str]:
        return []


class FcmPush:
    """Firebase Cloud Messaging, HTTP v1 API, authenticated with a service account."""
    live = True
    background = True
    SCOPE = "https://www.googleapis.com/auth/firebase.messaging"

    def __init__(self, service_account_path: str):
        with open(service_account_path, encoding="utf-8") as handle:
            self.account = json.load(handle)
        self._token: str | None = None
        self._token_expiry = 0.0
        self._lock = threading.Lock()

    def _access_token(self) -> str:
        with self._lock:
            if self._token and time.time() < self._token_expiry - 60:
                return self._token
            issued = int(time.time())
            assertion = jwt.encode(
                {"iss": self.account["client_email"], "scope": self.SCOPE, "aud": self.account["token_uri"],
                 "iat": issued, "exp": issued + 3600},
                self.account["private_key"], algorithm="RS256")
            reply = httpx.post(self.account["token_uri"], timeout=15, data={
                "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": assertion})
            reply.raise_for_status()
            data = reply.json()
            self._token, self._token_expiry = data["access_token"], time.time() + int(data.get("expires_in", 3600))
            return self._token

    def send(self, tokens: list[str], title: str, body: str) -> list[str]:
        url = f"https://fcm.googleapis.com/v1/projects/{self.account['project_id']}/messages:send"
        dead: list[str] = []
        try:
            headers = {"Authorization": f"Bearer {self._access_token()}"}
        except (httpx.HTTPError, KeyError, ValueError) as exc:
            log.warning("Push skipped, could not authenticate with Firebase: %s", exc)
            return dead
        with httpx.Client(timeout=15, headers=headers) as client:
            for token in tokens:
                message = {"message": {"token": token, "notification": {"title": title, "body": body[:240]},
                                       "android": {"priority": "HIGH"}}}
                try:
                    reply = client.post(url, json=message)
                    if reply.status_code == 404 or "UNREGISTERED" in reply.text:
                        dead.append(token)  # app was uninstalled or the token rotated
                    elif reply.status_code >= 400:
                        log.warning("Push rejected (%s): %s", reply.status_code, reply.text[:200])
                except httpx.HTTPError as exc:
                    log.warning("Push failed: %s", exc)
        return dead


_gateway: PushGateway | None = None


def set_gateway(gateway: PushGateway | None) -> None:
    global _gateway
    _gateway = gateway


def get_gateway() -> PushGateway:
    global _gateway
    if _gateway is None:
        path = get_settings().fcm_service_account
        try:
            _gateway = FcmPush(path) if path else NoPush()
        except (OSError, ValueError, KeyError) as exc:
            log.error("Firebase service account could not be loaded (%s). Push is off.", exc)
            _gateway = NoPush()
    return _gateway


def _tokens_for(db: Session, audience: str, user_id: str | None) -> list[str]:
    if audience == "user":
        return list(db.scalars(select(DeviceToken.token).where(DeviceToken.user_id == user_id)))
    rows = db.execute(select(DeviceToken.token, User.role).outerjoin(User, User.id == DeviceToken.user_id)).all()
    if audience == "staff":
        return [t for t, role in rows if role not in (None, "reporter")]
    if audience == "reporters":
        return [t for t, role in rows if role in (None, "reporter")]  # signed-out phones are residents
    return [t for t, _ in rows]


def _deliver(items: list[tuple[str, str | None, str, str]]) -> None:
    gateway = get_gateway()
    with SessionLocal() as db:
        for audience, user_id, title, body in items:
            tokens = _tokens_for(db, audience, user_id)
            if not tokens:
                continue
            for dead in gateway.send(tokens, title, body):
                row = db.get(DeviceToken, dead)
                if row is not None:
                    db.delete(row)
        db.commit()


@event.listens_for(SessionLocal, "after_flush")
def _collect(session, _context) -> None:
    for obj in session.new:
        if isinstance(obj, Message):
            session.info.setdefault("push", []).append((obj.audience, obj.user_id, obj.title, obj.body))


@event.listens_for(SessionLocal, "after_rollback")
def _discard(session) -> None:
    session.info.pop("push", None)


@event.listens_for(SessionLocal, "after_commit")
def _dispatch(session) -> None:
    items = session.info.pop("push", [])
    gateway = get_gateway()
    if not items or not gateway.live:
        return
    if gateway.background:
        threading.Thread(target=_deliver, args=(items,), daemon=True).start()
    else:
        _deliver(items)


STATUS_COPY = {
    "under_review": ("An officer is looking at your report", "Report {code} is being reviewed."),
    "accepted": ("Your report was accepted", "Report {code} was confirmed as a real concern and will be followed up."),
    "assigned": ("A field officer is on it", "Report {code} has been given to a field officer."),
    "field_verified": ("An officer visited the site", "Report {code} was checked on the ground."),
    "resolved": ("Your report is closed", "Report {code} has been resolved. Thank you for protecting the Rwizi."),
    "rejected": ("Your report was not taken forward", "Report {code} could not be acted on. Open it to see why."),
}


def case_update(db: Session, report: Report) -> None:
    if not report.reporter_id or report.status not in STATUS_COPY:
        return
    title, body = STATUS_COPY[report.status]
    db.add(Message(kind="case", title=title, body=body.format(code=report.tracking_code),
                   audience="user", user_id=report.reporter_id, report_id=report.id))
