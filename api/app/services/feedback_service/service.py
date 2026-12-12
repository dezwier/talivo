"""Mail delivery for public feedback submissions."""
from __future__ import annotations

import logging
import smtplib
from dataclasses import dataclass
from email.message import EmailMessage

import requests

from app.core.config import settings
from app.schemas.feedback import FeedbackSubmitRequest

logger = logging.getLogger(__name__)


class FeedbackDeliveryError(RuntimeError):
    """Raised when feedback email delivery fails."""


@dataclass(slots=True)
class FeedbackEmailMetadata:
    """Request metadata included in feedback emails."""

    client_ip: str
    user_agent: str
    request_id: str


def _build_subject(payload: FeedbackSubmitRequest) -> str:
    return "Talivo Feedback"


def _build_text_body(payload: FeedbackSubmitRequest, meta: FeedbackEmailMetadata) -> str:
    app_version = payload.app_version.strip() if payload.app_version else "n/a"
    source = payload.source.strip() if payload.source else "talivo.org"
    return (
        "New feedback submission\n\n"
        f"Email: {payload.email}\n"
        f"Source: {source}\n"
        f"App version: {app_version}\n"
        f"Client IP: {meta.client_ip}\n"
        f"User-Agent: {meta.user_agent}\n"
        f"Request ID: {meta.request_id}\n\n"
        "Message:\n"
        f"{payload.message.strip()}\n"
    )


def _send_via_resend(subject: str, body: str, reply_to: str) -> bool:
    api_key = settings.feedback_resend_api_key.strip()
    if not api_key:
        return False
    sender = settings.feedback_from_email.strip()
    recipient = settings.feedback_to_email.strip()
    if not sender or not recipient:
        raise FeedbackDeliveryError(
            "FEEDBACK_FROM_EMAIL and FEEDBACK_TO_EMAIL are required when using Resend."
        )

    try:
        response = requests.post(
            "https://api.resend.com/emails",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
            },
            json={
                "from": sender,
                "to": [recipient],
                "reply_to": [reply_to],
                "subject": subject,
                "text": body,
            },
            timeout=15,
        )
    except requests.RequestException as exc:
        raise FeedbackDeliveryError(f"Resend delivery failed: {exc}") from exc
    if response.status_code >= 300:
        raise FeedbackDeliveryError(
            f"Resend delivery failed with status={response.status_code} body={response.text[:300]}"
        )
    return True


def _send_via_smtp(subject: str, body: str, reply_to: str) -> bool:
    host = settings.feedback_smtp_host.strip()
    if not host:
        return False

    recipient = settings.feedback_to_email.strip()
    sender = settings.feedback_from_email.strip()
    if not recipient or not sender:
        raise FeedbackDeliveryError(
            "FEEDBACK_FROM_EMAIL and FEEDBACK_TO_EMAIL are required when using SMTP."
        )

    port = settings.feedback_smtp_port
    username = settings.feedback_smtp_username.strip()
    password = settings.feedback_smtp_password.strip()
    use_tls = settings.feedback_smtp_use_tls

    msg = EmailMessage()
    msg["Subject"] = subject
    msg["From"] = sender
    msg["To"] = recipient
    msg["Reply-To"] = reply_to
    msg.set_content(body)

    try:
        with smtplib.SMTP(host=host, port=port, timeout=15) as server:
            if use_tls:
                server.starttls()
            if username:
                server.login(username, password)
            server.send_message(msg)
    except (smtplib.SMTPException, OSError) as exc:
        raise FeedbackDeliveryError(f"SMTP delivery failed: {exc}") from exc
    return True


def deliver_feedback_email(payload: FeedbackSubmitRequest, meta: FeedbackEmailMetadata) -> None:
    """Deliver feedback email using Resend first, then SMTP fallback."""

    subject = _build_subject(payload)
    body = _build_text_body(payload, meta)
    reply_to = str(payload.email)

    if _send_via_resend(subject, body, reply_to):
        logger.info("Feedback email delivered via Resend request_id=%s", meta.request_id)
        return
    if _send_via_smtp(subject, body, reply_to):
        logger.info("Feedback email delivered via SMTP request_id=%s", meta.request_id)
        return

    raise FeedbackDeliveryError(
        "No feedback email provider configured. Set FEEDBACK_RESEND_API_KEY or FEEDBACK_SMTP_HOST."
    )
