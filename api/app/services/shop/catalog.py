"""What the shop page reads and does: the sets and whether they can be bought, checkout, the waitlist.

A set can be bought when the shop has a Stripe key, the set is open, and its stock minus the
checkouts still open holds enough. Every other case reads "sold out" on the page.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from urllib.parse import urlsplit

from sqlalchemy import func
from sqlmodel import Session, select

from app.core.config import settings
from app.models.shop import ShopOrder, ShopProduct, ShopWaitlist
from app.services.shop import stripe_api

MAX_PER_ORDER = 5
# Stripe lets a Checkout Session expire 30 minutes after it is made at the earliest.
CHECKOUT_MINUTES = 31


class ShopError(Exception):
    def __init__(self, status: int, code: str, message: str):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


def utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def enabled() -> bool:
    return bool(settings.stripe_secret_key.strip())


def reserved(session: Session, product_id: int, now: datetime) -> int:
    """Sets held by checkouts that are still open."""
    total = session.exec(
        select(func.coalesce(func.sum(ShopOrder.quantity), 0)).where(
            ShopOrder.product_id == product_id,
            ShopOrder.status == "pending",
            ShopOrder.expires_at > now,
        )
    ).one()
    return int(total or 0)


def available(session: Session, product: ShopProduct, now: datetime) -> int:
    """How many can still be bought now: 0 while the shop or the set is closed."""
    if not enabled() or not product.is_open:
        return 0
    return max(0, product.stock - reserved(session, product.id, now))


@dataclass
class PublicProduct:
    sku: str
    level: str
    title: str
    learning_language: str
    native_language: str
    cards: int
    price_cents: int
    shipping_cents: int
    currency: str
    ships_within_days: int
    available: int


def catalog(session: Session, now: datetime | None = None) -> list[PublicProduct]:
    now = now or utcnow()
    products = session.exec(select(ShopProduct).order_by(ShopProduct.sort_order, ShopProduct.id)).all()
    return [
        PublicProduct(
            sku=p.sku,
            level=p.level,
            title=p.title,
            learning_language=p.learning_language,
            native_language=p.native_language,
            cards=p.cards,
            price_cents=p.price_cents,
            shipping_cents=p.shipping_cents,
            currency=p.currency,
            ships_within_days=p.ships_within_days,
            available=min(available(session, p, now), MAX_PER_ORDER),
        )
        for p in products
    ]


def _site() -> tuple[str, str]:
    """The shop page and its site's origin, without trailing slashes."""
    page = settings.shop_site_url.rstrip("/")
    parts = urlsplit(page)
    return page, f"{parts.scheme}://{parts.netloc}"


def start_checkout(session: Session, sku: str, quantity: int, now: datetime | None = None) -> str:
    """Hold the sets and return the Stripe Checkout page to send the buyer to."""
    now = now or utcnow()
    if not 1 <= quantity <= MAX_PER_ORDER:
        raise ShopError(422, "bad_quantity", f"Order 1 to {MAX_PER_ORDER} sets at a time.")
    product = session.exec(select(ShopProduct).where(ShopProduct.sku == sku).with_for_update()).first()
    if product is None:
        raise ShopError(404, "unknown_set", "That set does not exist.")
    if available(session, product, now) < quantity:
        raise ShopError(409, "sold_out", "Sold out. Join the waitlist and we will mail you when the next batch is in.")

    page, origin = _site()
    expires = now + timedelta(minutes=CHECKOUT_MINUTES)
    try:
        checkout = stripe_api.create_checkout_session(
            settings.stripe_secret_key.strip(),
            name=f"Talivo cards · {product.title}",
            description=f"{product.cards} flashcards in a walnut box, A7 landscape.",
            image_url=f"{origin}/work/talivo/shop/box-open.jpg",
            unit_amount_cents=product.price_cents,
            currency=product.currency,
            quantity=quantity,
            shipping_cents=product.shipping_cents,
            ship_countries=[c.strip().upper() for c in settings.shop_ship_countries.split(",") if c.strip()],
            success_url=f"{page}/shop/thanks/?session_id={{CHECKOUT_SESSION_ID}}",
            cancel_url=f"{page}/#shop",
            expires_at=int(expires.replace(tzinfo=timezone.utc).timestamp()),
            metadata={"app": "talivo", "sku": product.sku, "quantity": str(quantity)},
        )
    except stripe_api.StripeError as exc:
        session.rollback()
        raise ShopError(502, "stripe_failed", "Payments are not available right now. Please try again later.") from exc

    session.add(
        ShopOrder(
            stripe_session_id=checkout["id"],
            product_id=product.id,
            quantity=quantity,
            currency=product.currency,
            created_at=now,
            expires_at=expires,
        )
    )
    session.commit()
    return checkout["url"]


def order_status(session: Session, stripe_session_id: str) -> dict | None:
    """For the thank-you page: no name or address, only what was bought and where it stands."""
    order = session.exec(select(ShopOrder).where(ShopOrder.stripe_session_id == stripe_session_id)).first()
    if order is None:
        return None
    product = session.get(ShopProduct, order.product_id)
    return {
        "status": order.status,
        "quantity": order.quantity,
        "title": product.title if product else "",
        "ships_within_days": product.ships_within_days if product else None,
    }


def join_waitlist(session: Session, email: str, wish: str) -> None:
    email = email.strip().lower()
    wish = " ".join(wish.split())[:120]
    exists = session.exec(
        select(ShopWaitlist).where(ShopWaitlist.email == email, ShopWaitlist.wish == wish)
    ).first()
    if exists is None:
        session.add(ShopWaitlist(email=email, wish=wish))
        session.commit()
