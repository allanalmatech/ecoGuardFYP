"""Sending text messages and e-mail. Each channel is a small interface with a
real provider and a log-only stand-in, so development never needs credentials."""
import logging
import smtplib
from email.message import EmailMessage
from typing import Protocol

import httpx

from ..config import get_settings

log = logging.getLogger("ecoguard.outbound")


class Sender(Protocol):
    live: bool

    def send(self, to: str, text: str) -> bool: ...


class LogOnly:
    """Used when no provider is configured. Nothing leaves the server."""
    live = False

    def send(self, to: str, text: str) -> bool:
        log.info("message not delivered (no provider configured) to %s", to)
        return False


class AfricasTalkingSms:
    """Africa's Talking bulk SMS, widely used in Uganda. https://africastalking.com"""
    live = True
    URL = "https://api.africastalking.com/version1/messaging"

    def __init__(self, username: str, api_key: str, sender_id: str = ""):
        self.username, self.api_key, self.sender_id = username, api_key, sender_id

    def send(self, to: str, text: str) -> bool:
        data = {"username": self.username, "to": to, "message": text}
        if self.sender_id:
            data["from"] = self.sender_id
        try:
            reply = httpx.post(self.URL, data=data, timeout=15,
                               headers={"apiKey": self.api_key, "Accept": "application/json"})
            reply.raise_for_status()
            return True
        except httpx.HTTPError as exc:
            log.warning("SMS to %s failed: %s", to, exc)
            return False


class SmtpEmail:
    live = True

    def __init__(self, host: str, port: int, user: str, password: str, sender: str):
        self.host, self.port, self.user, self.password, self.sender = host, port, user, password, sender

    def send(self, to: str, text: str) -> bool:
        message = EmailMessage()
        message["From"], message["To"], message["Subject"] = self.sender or self.user, to, "Your EcoGuard code"
        message.set_content(text)
        try:
            with smtplib.SMTP(self.host, self.port, timeout=15) as smtp:
                smtp.starttls()
                if self.user:
                    smtp.login(self.user, self.password)
                smtp.send_message(message)
            return True
        except (smtplib.SMTPException, OSError) as exc:
            log.warning("E-mail to %s failed: %s", to, exc)
            return False


_overrides: dict[str, Sender] = {}


def override(channel: str, sender: Sender | None) -> None:
    """Tests and custom deployments can swap a channel ("sms" or "email")."""
    if sender is None:
        _overrides.pop(channel, None)
    else:
        _overrides[channel] = sender


def sms() -> Sender:
    if "sms" in _overrides:
        return _overrides["sms"]
    s = get_settings()
    if s.sms_provider == "africastalking" and s.at_api_key:
        return AfricasTalkingSms(s.at_username, s.at_api_key, s.at_sender_id)
    return LogOnly()


def email() -> Sender:
    if "email" in _overrides:
        return _overrides["email"]
    s = get_settings()
    if s.smtp_host:
        return SmtpEmail(s.smtp_host, s.smtp_port, s.smtp_user, s.smtp_password, s.smtp_from)
    return LogOnly()
