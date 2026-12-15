"""The few Stripe calls the shop needs, over HTTPS with ``requests`` (no SDK).

- ``create_checkout_session``: a hosted Checkout page for one or more sets, with shipping;
- ``verify_webhook``: Stripe's ``Stripe-Signature`` header, checked as Stripe documents it
  (https://docs.stripe.com/webhooks#verify-manually).
"""
from __future__ import annotations

import hashlib
import hmac
import json
import time
from dataclasses import dataclass
from typing import Any

import requests

API = "https://api.stripe.com/v1"
# A signed event older than this is refused (Stripe's own libraries use 5 minutes).
TOLERANCE_SECONDS = 300


@dataclass
class LineItem:
    name: str
    description: str
    image_url: str | None
    unit_amount_cents: int
    quantity: int


class StripeError(RuntimeError):
    """Stripe refused or could not be reached."""


def _flatten(data: dict[str, Any], prefix: str = "") -> list[tuple[str, str]]:
    """Stripe's form encoding: a[b][0][c]=v."""
    out: list[tuple[str, str]] = []
    for key, value in data.items():
        name = f"{prefix}[{key}]" if prefix else key
        if isinstance(value, dict):
            out += _flatten(value, name)
        elif isinstance(value, (list, tuple)):
            for i, item in enumerate(value):
                if isinstance(item, dict):
                    out += _flatten(item, f"{name}[{i}]")
                else:
                    out.append((f"{name}[{i}]", _str(item)))
        elif value is not None:
            out.append((name, _str(value)))
    return out


def _str(value: Any) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    return str(value)


def _post(secret_key: str, path: str, data: dict[str, Any]) -> dict[str, Any]:
    try:
        res = requests.post(f"{API}{path}", data=_flatten(data), auth=(secret_key, ""), timeout=20)
    except requests.RequestException as exc:
        raise StripeError(f"Stripe unreachable: {exc}") from exc
    body = res.json() if res.content else {}
    if res.status_code >= 300:
        message = (body.get("error") or {}).get("message") or res.text[:300]
        raise StripeError(f"Stripe {res.status_code}: {message}")
    return body


def create_checkout_session(
    secret_key: str,
    *,
    line_items: list[LineItem],
    currency: str,
    shipping_cents: int,
    ship_countries: list[str],
    success_url: str,
    cancel_url: str,
    expires_at: int,
    metadata: dict[str, str],
) -> dict[str, Any]:
    """A Checkout Session in payment mode; returns Stripe's object (``id``, ``url``)."""

    def line(item: LineItem) -> dict[str, Any]:
        product_data: dict[str, Any] = {"name": item.name, "description": item.description}
        if item.image_url:
            product_data["images"] = [item.image_url]
        return {
            "quantity": item.quantity,
            "price_data": {"currency": currency, "unit_amount": item.unit_amount_cents, "product_data": product_data},
        }

    return _post(
        secret_key,
        "/checkout/sessions",
        {
            "mode": "payment",
            "line_items": [line(item) for item in line_items],
            "shipping_address_collection": {"allowed_countries": ship_countries},
            "shipping_options": [
                {
                    "shipping_rate_data": {
                        "type": "fixed_amount",
                        "display_name": "Post",
                        "fixed_amount": {"amount": shipping_cents, "currency": currency},
                    }
                }
            ],
            "phone_number_collection": {"enabled": True},
            "success_url": success_url,
            "cancel_url": cancel_url,
            "expires_at": expires_at,
            "metadata": metadata,
            "payment_intent_data": {"metadata": metadata},
        },
    )


def verify_webhook(payload: bytes, header: str, secret: str, now: float | None = None) -> dict[str, Any]:
    """The event, if ``header`` signs ``payload`` with ``secret``; raises ``StripeError`` otherwise."""
    if not secret:
        raise StripeError("STRIPE_WEBHOOK_SECRET is not set")
    parts: dict[str, list[str]] = {}
    for item in (header or "").split(","):
        key, _, value = item.strip().partition("=")
        parts.setdefault(key, []).append(value)
    try:
        timestamp = int(parts["t"][0])
    except (KeyError, ValueError) as exc:
        raise StripeError("No timestamp in Stripe-Signature") from exc
    signed = f"{timestamp}.".encode() + payload
    expected = hmac.new(secret.encode(), signed, hashlib.sha256).hexdigest()
    if not any(hmac.compare_digest(expected, sig) for sig in parts.get("v1", [])):
        raise StripeError("Stripe-Signature does not match")
    if abs((now if now is not None else time.time()) - timestamp) > TOLERANCE_SECONDS:
        raise StripeError("Stripe-Signature is too old")
    try:
        return json.loads(payload)
    except ValueError as exc:
        raise StripeError("Webhook body is not JSON") from exc


def sign_for_tests(payload: bytes, secret: str, timestamp: int) -> str:
    """A Stripe-Signature header for ``payload``, as Stripe would send it."""
    sig = hmac.new(secret.encode(), f"{timestamp}.".encode() + payload, hashlib.sha256).hexdigest()
    return f"t={timestamp},v1={sig}"
