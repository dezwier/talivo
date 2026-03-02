"""
Subscription service - derive premium status from subscription table at read time.
"""
from sqlmodel import Session, select
from typing import Iterable, Optional
from datetime import datetime, timezone

from app.models.subscription import Subscription


ACTIVE_STATUSES = ("active", "in_grace_period")

# Far-future expiry for "eternal" legacy grants
ETERNAL_EXPIRY = datetime(2099, 12, 31, 23, 59, 59, tzinfo=timezone.utc)


def is_user_subscriber(session: Session, user_id: int) -> bool:
    """
    True if user has at least one subscription with status in ('active', 'in_grace_period')
    and expires_at_utc > now().
    """
    now = datetime.now(timezone.utc)
    stmt = (
        select(Subscription.user_id)
        .where(Subscription.user_id == user_id)
        .where(Subscription.status.in_(ACTIVE_STATUSES))
        .where(Subscription.expires_at_utc > now)
        .where(Subscription.revoked_at_utc.is_(None))
        .limit(1)
    )
    return session.exec(stmt).first() is not None


def get_subscriber_user_ids(session: Session, user_ids: Iterable[int]) -> set[int]:
    """
    Return set of user_ids (from the given iterable) that have an active subscription.
    One query for batch use when building multiple UserResponses.
    """
    ids = list(user_ids)
    if not ids:
        return set()
    now = datetime.now(timezone.utc)
    stmt = (
        select(Subscription.user_id)
        .where(Subscription.user_id.in_(ids))
        .where(Subscription.status.in_(ACTIVE_STATUSES))
        .where(Subscription.expires_at_utc > now)
        .where(Subscription.revoked_at_utc.is_(None))
        .distinct()
    )
    return set(session.exec(stmt).all())


def active_subscriber_subquery():
    """
    Return a SQLAlchemy subquery (select) of user_id for users with an active subscription.
    Use in leaderboard/trophy queries: .where(User.id.in_(active_subscriber_subquery())).
    """
    now = datetime.now(timezone.utc)
    return (
        select(Subscription.user_id)
        .where(Subscription.status.in_(ACTIVE_STATUSES))
        .where(Subscription.expires_at_utc > now)
        .where(Subscription.revoked_at_utc.is_(None))
        .distinct()
    )


def grant_legacy_subscription(
    session: Session,
    user_id: int,
    expires_at: Optional[datetime] = None,
) -> Subscription:
    """
    Give a user premium via a legacy subscription (backend grant, no store).
    Idempotent: if the user already has a legacy row, it is updated to active
    with the given expiry and any revoke is cleared.
    Caller must commit.
    """
    now = datetime.now(timezone.utc)
    expiry = expires_at if expires_at is not None else ETERNAL_EXPIRY
    existing = session.exec(
        select(Subscription).where(
            Subscription.user_id == user_id,
            Subscription.store == "legacy",
        )
    ).first()
    if existing:
        existing.status = "active"
        existing.expires_at_utc = expiry
        existing.revoked_at_utc = None
        existing.updated_at = now
        session.add(existing)
        session.refresh(existing)
        return existing
    sub = Subscription(
        user_id=user_id,
        store="legacy",
        store_subscription_id=f"legacy-{user_id}",
        product_id="premium",
        status="active",
        expires_at_utc=expiry,
        started_at_utc=now,
        revoked_at_utc=None,
    )
    session.add(sub)
    session.flush()
    session.refresh(sub)
    return sub
