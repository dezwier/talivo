"""The card shop: printed card sets sold on learnfromdata.ai/talivo, paid through Stripe Checkout.

A product is one printed set: one pack of the app (``A1.1``) in one language pair (Lithuanian for
English speakers). An order is one Stripe Checkout and holds one or more of them (``ShopOrderItem``).
Stock is what is on the shelf; checkouts that are still open hold some of it back
(``ShopOrder.status == "pending"`` until ``expires_at``), so two buyers never get the last set.
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import JSON, Column, UniqueConstraint
from sqlmodel import Field, SQLModel


class ShopProduct(SQLModel, table=True):
    __tablename__ = "shop_product"

    id: Optional[int] = Field(default=None, primary_key=True)
    # Stable id in links, Stripe metadata and orders: ``a1.1-lt-en``.
    sku: str = Field(max_length=64, unique=True, index=True)
    level: str = Field(max_length=16)  # CEFR pack: A1.1
    learning_language: str = Field(max_length=16)  # language code, as in the app
    native_language: str = Field(max_length=16)
    title: str = Field(max_length=120)  # A1.1 Vocab · Lithuanian for English speakers
    cards: int = 100
    price_cents: int = 1999
    shipping_cents: int = 500
    currency: str = Field(default="eur", max_length=3)
    stock: int = 0  # sets on the shelf; paid orders take from it
    # Closed: sold out to the buyer whatever the stock, and the page offers the waitlist.
    is_open: bool = False
    ships_within_days: int = 7
    sort_order: int = 0
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)


class ShopOrder(SQLModel, table=True):
    """One Stripe Checkout: pending while it is open, then paid, shipped, or expired."""

    __tablename__ = "shop_order"

    id: Optional[int] = Field(default=None, primary_key=True)
    stripe_session_id: str = Field(max_length=255, unique=True, index=True)
    stripe_payment_intent: Optional[str] = Field(default=None, max_length=255)
    # The order's lines are its ShopOrderItem rows; these two only sum them up: its first set,
    # and how many sets it holds in all.
    product_id: int = Field(foreign_key="shop_product.id", index=True)
    quantity: int = 1
    # pending -> paid -> shipped; pending -> expired; paid -> cancelled (refund in Stripe).
    status: str = Field(default="pending", max_length=16, index=True)
    amount_total_cents: Optional[int] = None
    currency: str = Field(default="eur", max_length=3)
    email: Optional[str] = Field(default=None, max_length=320)
    name: Optional[str] = Field(default=None, max_length=200)
    phone: Optional[str] = Field(default=None, max_length=40)
    # Stripe's address: line1, line2, postal_code, city, state, country.
    shipping_address: Optional[dict] = Field(default=None, sa_column=Column(JSON))
    tracking_url: Optional[str] = Field(default=None, max_length=500)
    note: Optional[str] = None  # the admin's own note
    created_at: datetime = Field(default_factory=datetime.utcnow, index=True)
    expires_at: datetime  # when an unpaid checkout stops holding stock
    paid_at: Optional[datetime] = None
    shipped_at: Optional[datetime] = None


class ShopOrderItem(SQLModel, table=True):
    """One line of an order: so many of one set."""

    __tablename__ = "shop_order_item"

    id: Optional[int] = Field(default=None, primary_key=True)
    order_id: int = Field(foreign_key="shop_order.id", index=True)
    product_id: int = Field(foreign_key="shop_product.id", index=True)
    quantity: int = 1


class ShopWaitlist(SQLModel, table=True):
    """Who wants to hear when a set is back. ``sku`` empty: any set, or a pair we do not sell yet."""

    __tablename__ = "shop_waitlist"
    __table_args__ = (UniqueConstraint("email", "wish", name="uq_shop_waitlist_email_wish"),)

    id: Optional[int] = Field(default=None, primary_key=True)
    email: str = Field(max_length=320, index=True)
    # What they asked for: a product's sku, or the language they want ("Lithuanian").
    wish: str = Field(default="", max_length=120)
    created_at: datetime = Field(default_factory=datetime.utcnow)
    notified_at: Optional[datetime] = None
