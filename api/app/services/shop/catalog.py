"""What the shop page reads and does: the sets and whether they can be bought, the app's packs,
checkout, the waitlist.

A set can be bought when the shop has a Stripe key, the set is open, and its stock minus the
checkouts still open holds enough. Every other case reads "sold out" on the page. One checkout
can hold several sets (A1.1 and A1.2, say): each is a line of the order.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from urllib.parse import urlsplit

from sqlalchemy import func
from sqlmodel import Session, select

from app.core.config import settings
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.shop import ShopOrder, ShopOrderItem, ShopProduct, ShopWaitlist
from app.models.topic import Topic
from app.services.concept_service.cefr_topics import (
    pack_number,
    parse_cefr_vocab_topic_name,
)
from app.services.concept_service.pack_order import pack_rank
from app.services.shop import stripe_api

MAX_PER_ORDER = 5  # of one set
MAX_SETS_PER_ORDER = 10  # in all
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
        select(func.coalesce(func.sum(ShopOrderItem.quantity), 0))
        .join(ShopOrder, ShopOrder.id == ShopOrderItem.order_id)
        .where(
            ShopOrderItem.product_id == product_id,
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


def order_lines(session: Session, order: ShopOrder) -> list[tuple[ShopProduct, int]]:
    """An order's sets and how many of each, in the order they were added."""
    items = session.exec(
        select(ShopOrderItem).where(ShopOrderItem.order_id == order.id).order_by(ShopOrderItem.id)
    ).all()
    lines = [(session.get(ShopProduct, i.product_id), i.quantity) for i in items]
    return [(p, q) for p, q in lines if p is not None]


def lines_text(lines: list[tuple[ShopProduct, int]]) -> str:
    """``1 × A1.1 · Italian for English speakers, 2 × A1.2 · ...``"""
    return ", ".join(f"{q} × {p.title}" for p, q in lines)


def app_packs(session: Session) -> list[dict]:
    """The app's vocab packs (public ``A1.1 Vocab``, ``A1.2 Vocab``, ...) in level order, with
    how many cards each holds: what a printed set can be."""
    rows = session.exec(
        select(Topic.name, func.count(ConceptTopic.concept_id))
        .join(ConceptTopic, ConceptTopic.topic_id == Topic.id, isouter=True)
        .where(Topic.visibility == TopicVisibility.PUBLIC, Topic.word_type == TopicWordType.WORDS)
        .group_by(Topic.id, Topic.name)
    ).all()
    packs: dict[str, dict] = {}
    for name, cards in rows:
        rank = pack_rank(name)
        if rank is None or not cards:
            continue
        level = f"{parse_cefr_vocab_topic_name(name)}.{pack_number(name)}"
        if level not in packs:
            packs[level] = {"level": level, "cards": int(cards), "rank": rank}
    ordered = sorted(packs.values(), key=lambda p: p["rank"])
    return [{"level": p["level"], "cards": p["cards"]} for p in ordered]


def _site() -> tuple[str, str]:
    """The shop page and its site's origin, without trailing slashes."""
    page = settings.shop_site_url.rstrip("/")
    parts = urlsplit(page)
    return page, f"{parts.scheme}://{parts.netloc}"


def start_checkout(session: Session, items: list[tuple[str, int]], now: datetime | None = None) -> str:
    """Hold the sets (sku and how many of each) and return the Stripe Checkout page to send the
    buyer to. One shipping fee per order: the highest of its sets'."""
    now = now or utcnow()
    wanted: dict[str, int] = {}
    for sku, quantity in items:
        wanted[sku] = wanted.get(sku, 0) + quantity
    if not wanted or any(not 1 <= q <= MAX_PER_ORDER for q in wanted.values()):
        raise ShopError(422, "bad_quantity", f"Order 1 to {MAX_PER_ORDER} of each set.")
    if sum(wanted.values()) > MAX_SETS_PER_ORDER:
        raise ShopError(422, "bad_quantity", f"Order at most {MAX_SETS_PER_ORDER} sets at a time.")
    lines: list[tuple[ShopProduct, int]] = []
    for sku in sorted(wanted):  # one lock order for every checkout
        product = session.exec(select(ShopProduct).where(ShopProduct.sku == sku).with_for_update()).first()
        if product is None:
            raise ShopError(404, "unknown_set", "That set does not exist.")
        if available(session, product, now) < wanted[sku]:
            raise ShopError(
                409, "sold_out", f"{product.title} is sold out. Join the waitlist and we will mail you when the next batch is in."
            )
        lines.append((product, wanted[sku]))
    order_of = {sku: i for i, (sku, _) in enumerate(items)}
    lines.sort(key=lambda line: order_of[line[0].sku])
    currency = lines[0][0].currency
    if any(p.currency != currency for p, _ in lines):
        raise ShopError(422, "mixed_currency", "These sets cannot be bought together.")

    page, origin = _site()
    expires = now + timedelta(minutes=CHECKOUT_MINUTES)
    try:
        checkout = stripe_api.create_checkout_session(
            settings.stripe_secret_key.strip(),
            line_items=[
                stripe_api.LineItem(
                    name=f"Talivo cards · {p.title}",
                    description=f"{p.cards} flashcards in a walnut box, A7 landscape.",
                    image_url=f"{origin}/work/talivo/shop/box-open.jpg",
                    unit_amount_cents=p.price_cents,
                    quantity=q,
                )
                for p, q in lines
            ],
            currency=currency,
            shipping_cents=max(p.shipping_cents for p, _ in lines),
            ship_countries=[c.strip().upper() for c in settings.shop_ship_countries.split(",") if c.strip()],
            success_url=f"{page}/shop/thanks/?session_id={{CHECKOUT_SESSION_ID}}",
            cancel_url=f"{page}/#shop",
            expires_at=int(expires.replace(tzinfo=timezone.utc).timestamp()),
            metadata={"app": "talivo", "sets": ",".join(f"{p.sku}:{q}" for p, q in lines)[:500]},
        )
    except stripe_api.StripeError as exc:
        session.rollback()
        raise ShopError(502, "stripe_failed", "Payments are not available right now. Please try again later.") from exc

    order = ShopOrder(
        stripe_session_id=checkout["id"],
        product_id=lines[0][0].id,
        quantity=sum(q for _, q in lines),
        currency=currency,
        created_at=now,
        expires_at=expires,
    )
    session.add(order)
    session.flush()
    for p, q in lines:
        session.add(ShopOrderItem(order_id=order.id, product_id=p.id, quantity=q))
    session.commit()
    return checkout["url"]


def order_status(session: Session, stripe_session_id: str) -> dict | None:
    """For the thank-you page: no name or address, only what was bought and where it stands."""
    order = session.exec(select(ShopOrder).where(ShopOrder.stripe_session_id == stripe_session_id)).first()
    if order is None:
        return None
    lines = order_lines(session, order)
    return {
        "status": order.status,
        "quantity": order.quantity,
        "title": lines_text(lines) if len(lines) > 1 else (lines[0][0].title if lines else ""),
        "ships_within_days": max((p.ships_within_days for p, _ in lines), default=None),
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
