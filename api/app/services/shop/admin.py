"""The admin's Shop page: the sets (price, stock, open or closed), the orders to pack, the waitlist."""
from __future__ import annotations

import re
from datetime import datetime
from typing import Any

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.language import Language
from app.models.shop import ShopOrder, ShopProduct, ShopWaitlist
from app.services.shop import emails
from app.services.shop.catalog import (
    ShopError,
    available,
    enabled,
    order_lines,
    reserved,
    utcnow,
)

# The admin lists these; expired checkouts only count.
ORDER_STATUSES = ("pending", "paid", "shipped", "cancelled")
EDITABLE = ("title", "cards", "price_cents", "shipping_cents", "stock", "is_open", "ships_within_days", "sort_order")
_LEVEL = re.compile(r"^[ABC][12](\.\d+)?$")


def _iso(value: datetime | None) -> str | None:
    return value.isoformat() + "Z" if value else None


def product_row(session: Session, p: ShopProduct, now: datetime) -> dict[str, Any]:
    return {
        "id": p.id,
        "sku": p.sku,
        "level": p.level,
        "learning_language": p.learning_language,
        "native_language": p.native_language,
        "title": p.title,
        "cards": p.cards,
        "price_cents": p.price_cents,
        "shipping_cents": p.shipping_cents,
        "currency": p.currency,
        "stock": p.stock,
        "reserved": reserved(session, p.id, now),
        "available": available(session, p, now),
        "is_open": p.is_open,
        "ships_within_days": p.ships_within_days,
        "sort_order": p.sort_order,
    }


def order_row(session: Session, o: ShopOrder) -> dict[str, Any]:
    lines = order_lines(session, o)
    return {
        "id": o.id,
        "items": [{"sku": p.sku, "title": p.title, "quantity": q} for p, q in lines],
        "sku": lines[0][0].sku if lines else "?",
        "quantity": o.quantity,
        "status": o.status,
        "amount_total_cents": o.amount_total_cents,
        "currency": o.currency,
        "email": o.email,
        "name": o.name,
        "phone": o.phone,
        "address": emails.address_lines(o.shipping_address),
        "tracking_url": o.tracking_url,
        "note": o.note,
        "stripe_payment_intent": o.stripe_payment_intent,
        "created_at": _iso(o.created_at),
        "paid_at": _iso(o.paid_at),
        "shipped_at": _iso(o.shipped_at),
    }


def overview(session: Session, limit: int = 200) -> dict[str, Any]:
    now = utcnow()
    products = session.exec(select(ShopProduct).order_by(ShopProduct.sort_order, ShopProduct.id)).all()
    orders = session.exec(
        select(ShopOrder)
        .where(ShopOrder.status.in_(ORDER_STATUSES))
        .order_by(ShopOrder.created_at.desc())
        .limit(limit)
    ).all()
    waitlist = session.exec(select(ShopWaitlist).order_by(ShopWaitlist.created_at.desc())).all()
    counts = dict(
        session.exec(select(ShopOrder.status, func.count()).group_by(ShopOrder.status)).all()
    )
    return {
        "enabled": enabled(),
        "products": [product_row(session, p, now) for p in products],
        "orders": [order_row(session, o) for o in orders if o.status != "pending" or o.expires_at > now],
        "counts": {s: int(counts.get(s, 0)) for s in (*ORDER_STATUSES, "expired")},
        "waitlist": [
            {"id": w.id, "email": w.email, "wish": w.wish, "created_at": _iso(w.created_at), "notified_at": _iso(w.notified_at)}
            for w in waitlist
        ],
    }


def _language_name(session: Session, code: str) -> str:
    lang = session.get(Language, code)
    return lang.name if lang else code.upper()


def create_product(session: Session, level: str, learning: str, native: str, title: str | None) -> ShopProduct:
    level, learning, native = level.strip().upper(), learning.strip().lower(), native.strip().lower()
    if not _LEVEL.match(level):
        raise ShopError(422, "bad_level", "Level looks like A1.1, A2 or B1.3.")
    if not learning or not native or learning == native:
        raise ShopError(422, "bad_languages", "Pick two different languages.")
    sku = f"{level.lower()}-{learning}-{native}"
    if session.exec(select(ShopProduct).where(ShopProduct.sku == sku)).first():
        raise ShopError(409, "exists", f"{sku} already exists.")
    product = ShopProduct(
        sku=sku,
        level=level,
        learning_language=learning,
        native_language=native,
        title=(title or "").strip()
        or f"{level} · {_language_name(session, learning)} for {_language_name(session, native)} speakers",
    )
    session.add(product)
    session.commit()
    session.refresh(product)
    return product


def update_product(session: Session, sku: str, changes: dict[str, Any]) -> ShopProduct:
    product = session.exec(select(ShopProduct).where(ShopProduct.sku == sku)).first()
    if product is None:
        raise ShopError(404, "unknown_set", "That set does not exist.")
    for key, value in changes.items():
        if key in EDITABLE and value is not None:
            setattr(product, key, value)
    product.updated_at = utcnow()
    session.commit()
    session.refresh(product)
    return product


def _get_order(session: Session, order_id: int) -> ShopOrder:
    order = session.get(ShopOrder, order_id)
    if order is None:
        raise ShopError(404, "unknown_order", "That order does not exist.")
    return order


def mark_shipped(session: Session, order_id: int, tracking_url: str | None, notify: bool = True) -> ShopOrder:
    order = _get_order(session, order_id)
    if order.status not in ("paid", "shipped"):
        raise ShopError(409, "not_paid", "Only paid orders can be shipped.")
    first_time = order.status == "paid"
    order.status = "shipped"
    order.tracking_url = (tracking_url or "").strip() or order.tracking_url
    order.shipped_at = order.shipped_at or utcnow()
    session.commit()
    lines = order_lines(session, order)
    if notify and first_time and lines:
        emails.order_shipped(order, lines)
    return order


def cancel(session: Session, order_id: int, restock: bool) -> ShopOrder:
    """After a refund in Stripe: the order leaves the list, its sets back on the shelf if asked."""
    order = _get_order(session, order_id)
    if order.status not in ("paid", "shipped"):
        raise ShopError(409, "not_paid", "Only paid orders can be cancelled.")
    order.status = "cancelled"
    if restock:
        for product, quantity in order_lines(session, order):
            product.stock += quantity
    session.commit()
    return order


def set_note(session: Session, order_id: int, note: str) -> ShopOrder:
    order = _get_order(session, order_id)
    order.note = note.strip() or None
    session.commit()
    return order


def mark_waitlist_notified(session: Session, ids: list[int]) -> int:
    rows = session.exec(select(ShopWaitlist).where(ShopWaitlist.id.in_(ids))).all()
    for row in rows:
        row.notified_at = utcnow()
    session.commit()
    return len(rows)
