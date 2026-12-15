"""Stripe's events for the shop's checkouts: paid, paid later (bank payments), or expired.

The Stripe account serves every learnfromdata app, so only checkouts this shop made (their
session id is in ``shop_order``) are handled; anything else is acknowledged and ignored. Every
event can arrive twice: each step is idempotent.
"""
from __future__ import annotations

import logging
from datetime import timedelta
from typing import Any

from sqlmodel import Session, select

from app.models.shop import ShopOrder, ShopProduct
from app.services.shop import emails
from app.services.shop.catalog import order_lines, utcnow

logger = logging.getLogger(__name__)

# A bank payment Stripe has not confirmed yet keeps holding the sets this long.
ASYNC_HOLD = timedelta(days=7)


def _order(session: Session, checkout: dict[str, Any]) -> ShopOrder | None:
    sid = checkout.get("id") or ""
    return session.exec(select(ShopOrder).where(ShopOrder.stripe_session_id == sid).with_for_update()).first()


def _copy_buyer(order: ShopOrder, checkout: dict[str, Any]) -> None:
    customer = checkout.get("customer_details") or {}
    shipping = (checkout.get("collected_information") or {}).get("shipping_details") or checkout.get(
        "shipping_details"
    ) or {}
    order.email = customer.get("email") or order.email
    order.name = shipping.get("name") or customer.get("name") or order.name
    order.phone = customer.get("phone") or order.phone
    address = shipping.get("address") or customer.get("address")
    if address:
        order.shipping_address = {k: address.get(k) for k in ("line1", "line2", "postal_code", "city", "state", "country")}
    if checkout.get("amount_total") is not None:
        order.amount_total_cents = int(checkout["amount_total"])
    order.stripe_payment_intent = checkout.get("payment_intent") or order.stripe_payment_intent


def _mark_paid(session: Session, order: ShopOrder, checkout: dict[str, Any]) -> bool:
    """True when this event made the order paid (False: it already was)."""
    _copy_buyer(order, checkout)
    if order.status in ("paid", "shipped", "cancelled"):
        session.commit()
        return False
    order.status = "paid"
    order.paid_at = utcnow()
    for line_product, quantity in order_lines(session, order):
        product = session.get(ShopProduct, line_product.id, with_for_update=True)
        product.stock -= quantity
        product.updated_at = utcnow()
        if product.stock < 0:
            logger.warning("Shop: %s oversold, stock %s", product.sku, product.stock)
    session.commit()
    return True


def handle(session: Session, event: dict[str, Any]) -> str:
    """Apply one Stripe event; returns what happened, for the log and the tests."""
    kind = event.get("type", "")
    checkout = (event.get("data") or {}).get("object") or {}
    if not kind.startswith("checkout.session."):
        return "ignored"
    order = _order(session, checkout)
    if order is None:
        return "ignored"

    if kind in ("checkout.session.completed", "checkout.session.async_payment_succeeded"):
        if kind == "checkout.session.completed" and checkout.get("payment_status") == "unpaid":
            # A bank payment: Stripe confirms it later. Keep the sets held meanwhile.
            _copy_buyer(order, checkout)
            order.expires_at = utcnow() + ASYNC_HOLD
            session.commit()
            return "awaiting_payment"
        if _mark_paid(session, order, checkout):
            lines = order_lines(session, order)
            if lines:
                emails.order_paid(order, lines)
            return "paid"
        return "already_paid"

    if kind in ("checkout.session.expired", "checkout.session.async_payment_failed"):
        if order.status == "pending":
            order.status = "expired"
            session.commit()
            return "expired"
        return "unchanged"
    return "ignored"
