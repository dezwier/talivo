"""
Subscription service - derive premium status from subscription table at read time.
"""
from sqlmodel import Session, select
from typing import Iterable, Optional
from datetime import datetime, timezone, timedelta

from app.core.exceptions import ConflictError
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
        session.flush()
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


def revoke_user_subscriber_access(session: Session, user_id: int) -> None:
    """
    Backend-overrule premium for a user by revoking all subscription rows.
    Caller must commit.
    """
    now = datetime.now(timezone.utc)
    rows = session.exec(
        select(Subscription).where(Subscription.user_id == user_id)
    ).all()
    for row in rows:
        if row.revoked_at_utc is None:
            row.revoked_at_utc = now
            row.updated_at = now
            session.add(row)


def _require_store_subscription_available(
    session: Session,
    *,
    store: str,
    store_subscription_id: str,
    user_id: int,
) -> Optional[Subscription]:
    """Return the row for this store id if present; raise if owned by another user."""
    existing_for_token = session.exec(
        select(Subscription).where(
            Subscription.store == store,
            Subscription.store_subscription_id == store_subscription_id,
        )
    ).first()
    if existing_for_token is not None and existing_for_token.user_id != user_id:
        raise ConflictError(
            "This purchase is already linked to another account"
        )
    return existing_for_token


def upsert_google_play_subscription(
    session: Session,
    user_id: int,
    purchase_token: str,
    product_id: str = "premium",
    expires_at_utc: Optional[datetime] = None,
    status: str = "active",
) -> Subscription:
    """
    Create or update a Google Play subscription row for the user.
    Caller must commit. When called from POST /auth/subscription, expires_at_utc and status
    come from Google Play API verification. If expires_at_utc is None (e.g. tests), uses now + 31 days.

    Purchase tokens are bound to a single account: registering a token already linked
    to a different user raises ConflictError.
    """
    now = datetime.now(timezone.utc)
    expiry = expires_at_utc if expires_at_utc is not None else now + timedelta(days=31)
    existing = _require_store_subscription_available(
        session,
        store="google_play",
        store_subscription_id=purchase_token,
        user_id=user_id,
    )
    if existing is None:
        existing = session.exec(
            select(Subscription).where(
                Subscription.user_id == user_id,
                Subscription.store == "google_play",
            )
        ).first()
    if existing:
        existing.store_subscription_id = purchase_token
        existing.product_id = product_id
        existing.status = status
        existing.expires_at_utc = expiry
        existing.revoked_at_utc = None
        existing.updated_at = now
        session.add(existing)
        session.flush()
        session.refresh(existing)
        return existing
    sub = Subscription(
        user_id=user_id,
        store="google_play",
        store_subscription_id=purchase_token,
        product_id=product_id,
        status=status,
        expires_at_utc=expiry,
        started_at_utc=now,
        revoked_at_utc=None,
    )
    session.add(sub)
    session.flush()
    session.refresh(sub)
    return sub


def upsert_app_store_subscription(
    session: Session,
    user_id: int,
    original_transaction_id: str,
    product_id: str = "premium",
    expires_at_utc: Optional[datetime] = None,
    status: str = "active",
) -> Subscription:
    """
    Create or update an App Store subscription row for the user.
    Caller must commit. If expires_at_utc is None (e.g. tests), uses now + 31 days.

    original_transaction_id values are bound to a single account: registering one
    already linked to a different user raises ConflictError.
    """
    now = datetime.now(timezone.utc)
    expiry = expires_at_utc if expires_at_utc is not None else now + timedelta(days=31)
    existing = _require_store_subscription_available(
        session,
        store="app_store",
        store_subscription_id=original_transaction_id,
        user_id=user_id,
    )
    if existing is None:
        existing = session.exec(
            select(Subscription).where(
                Subscription.user_id == user_id,
                Subscription.store == "app_store",
            )
        ).first()
    if existing:
        existing.store_subscription_id = original_transaction_id
        existing.product_id = product_id
        existing.status = status
        existing.expires_at_utc = expiry
        existing.revoked_at_utc = None
        existing.updated_at = now
        session.add(existing)
        session.flush()
        session.refresh(existing)
        return existing
    sub = Subscription(
        user_id=user_id,
        store="app_store",
        store_subscription_id=original_transaction_id,
        product_id=product_id,
        status=status,
        expires_at_utc=expiry,
        started_at_utc=now,
        revoked_at_utc=None,
    )
    session.add(sub)
    session.flush()
    session.refresh(sub)
    return sub
