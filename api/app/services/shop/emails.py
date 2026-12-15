"""The shop's emails: to the buyer when paid and when shipped, to us when an order comes in.

Sent like the feedback form's mail (Resend with FEEDBACK_RESEND_API_KEY, else SMTP), from
FEEDBACK_FROM_EMAIL. A mail that fails is logged and dropped: the order stands without it.
"""
from __future__ import annotations

import logging
import smtplib
from email.message import EmailMessage

import requests

from app.core.config import settings
from app.models.shop import ShopOrder, ShopProduct
from app.services.shop.catalog import lines_text

logger = logging.getLogger(__name__)


def money(cents: int | None, currency: str = "eur") -> str:
    symbol = "€" if currency.lower() == "eur" else currency.upper() + " "
    return f"{symbol}{(cents or 0) / 100:.2f}"


def address_lines(address: dict | None) -> list[str]:
    a = address or {}
    city = " ".join(p for p in (a.get("postal_code"), a.get("city")) if p)
    return [p for p in (a.get("line1"), a.get("line2"), city, a.get("state"), a.get("country")) if p]


def send(to: str, subject: str, text: str, reply_to: str | None = None) -> bool:
    """True when a provider took the mail."""
    sender = settings.feedback_from_email.strip()
    if not sender or not to:
        logger.warning("Shop mail not sent (no sender or recipient): %s", subject)
        return False
    reply = reply_to or settings.feedback_to_email.strip() or None
    key = settings.feedback_resend_api_key.strip()
    try:
        if key:
            body = {"from": sender, "to": [to], "subject": subject, "text": text}
            if reply:
                body["reply_to"] = [reply]
            res = requests.post(
                "https://api.resend.com/emails",
                headers={"Authorization": f"Bearer {key}"},
                json=body,
                timeout=15,
            )
            if res.status_code >= 300:
                logger.error("Shop mail failed via Resend: %s %s", res.status_code, res.text[:200])
                return False
            return True
        host = settings.feedback_smtp_host.strip()
        if host:
            msg = EmailMessage()
            msg["Subject"], msg["From"], msg["To"] = subject, sender, to
            if reply:
                msg["Reply-To"] = reply
            msg.set_content(text)
            with smtplib.SMTP(host=host, port=settings.feedback_smtp_port, timeout=15) as server:
                if settings.feedback_smtp_use_tls:
                    server.starttls()
                if settings.feedback_smtp_username.strip():
                    server.login(settings.feedback_smtp_username.strip(), settings.feedback_smtp_password.strip())
                server.send_message(msg)
            return True
    except (requests.RequestException, smtplib.SMTPException, OSError) as exc:
        logger.error("Shop mail failed: %s", exc)
        return False
    logger.warning("Shop mail not sent (no mail provider): %s", subject)
    return False


def _greeting(order: ShopOrder) -> str:
    first = (order.name or "").split(" ")[0].strip()
    return f"Hi {first}," if first else "Hi,"


def order_paid(order: ShopOrder, lines: list[tuple[ShopProduct, int]]) -> None:
    """Thanks to the buyer, and a note to us with what to pack and where it goes."""
    sets = lines_text(lines)
    ships_within_days = max(p.ships_within_days for p, _ in lines)
    if order.email:
        send(
            order.email,
            f"Your Talivo cards are on their way soon (order {order.id})",
            "\n".join(
                [
                    _greeting(order),
                    "",
                    f"Thank you for your order: {sets}, {money(order.amount_total_cents, order.currency)} in all.",
                    (
                        f"We pack orders by hand and post them within {ships_within_days} days. "
                        "You will get another mail when yours is on its way."
                    ),
                    "",
                    "Shipping to:",
                    *address_lines(order.shipping_address),
                    "",
                    "Questions? Just reply to this mail.",
                    "",
                    "Talivo · learnfromdata.ai/talivo",
                ]
            ),
        )
    notify = settings.shop_notify_email.strip() or settings.feedback_to_email.strip()
    if notify:
        send(
            notify,
            f"New Talivo order {order.id}: {sets}",
            "\n".join(
                [
                    sets,
                    f"Paid: {money(order.amount_total_cents, order.currency)}",
                    "",
                    order.name or "",
                    *address_lines(order.shipping_address),
                    order.email or "",
                    order.phone or "",
                    "",
                    "Pack it, then mark it shipped: https://private.learnfromdata.ai/admin/talivo/app/shop",
                ]
            ),
            reply_to=order.email,
        )


def order_shipped(order: ShopOrder, sets: list[tuple[ShopProduct, int]]) -> None:
    if not order.email:
        return
    if len(sets) == 1:
        product, quantity = sets[0]
        what = f"Your {product.title} is" if quantity == 1 else f"Your {quantity} sets of {product.title} are"
    else:
        what = f"Your Talivo cards ({lines_text(sets)}) are"
    lines = [_greeting(order), "", f"{what} in the post."]
    if order.tracking_url:
        lines += ["", f"Follow it here: {order.tracking_url}"]
    lines += [
        "",
        "While you wait: the Talivo app has the same cards with sound, and reviews them for you.",
        "learnfromdata.ai/talivo",
        "",
        "Enjoy the cards!",
        "Talivo",
    ]
    send(order.email, f"Your Talivo cards are on their way (order {order.id})", "\n".join(lines))
