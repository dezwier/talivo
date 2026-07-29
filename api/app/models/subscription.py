"""
Subscription model - one row per user per store (google_play, app_store, legacy).
Premium is derived: user has active subscription if status in ('active', 'in_grace_period') and expires_at_utc > now().
"""
from sqlalchemy import UniqueConstraint
from sqlmodel import SQLModel, Field, Relationship
from typing import Optional, TYPE_CHECKING
from datetime import datetime

if TYPE_CHECKING:
    from app.models.user import User


class Subscription(SQLModel, table=True):
    """Subscription table - store-agnostic subscription state per user per store."""
    __tablename__ = "subscription"
    __table_args__ = (
        UniqueConstraint("user_id", "store", name="uq_subscription_user_store"),
        # Bind each store purchase id to at most one account (blocks token sharing).
        UniqueConstraint(
            "store",
            "store_subscription_id",
            name="uq_subscription_store_subscription_id",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    store: str = Field(max_length=32, index=True)  # google_play | app_store | legacy
    store_subscription_id: str = Field(max_length=512)  # purchase token, original_transaction_id, or legacy-{user_id}
    product_id: str = Field(max_length=64)  # e.g. premium
    status: str = Field(max_length=32)  # active | expired | canceled | in_grace_period
    expires_at_utc: datetime = Field()  # period end (both stores provide this)
    started_at_utc: Optional[datetime] = Field(default=None)
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)
    # When set, backend has overruled this subscription (e.g. revoke); user does not get premium.
    revoked_at_utc: Optional[datetime] = Field(default=None)

    # Relationships
    user: Optional["User"] = Relationship(back_populates="subscriptions")
