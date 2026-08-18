"""
Subscription service - derive premium status from subscription table at read time.
"""
from sqlmodel import Session, select
from typing import Iterable, Optional
from datetime import datetime, timezone, timedelta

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


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def _restore_payload_is_stale(
    existing: Subscription,
    *,
    new_expiry: datetime,
    new_status: str,
    new_store_subscription_id: str,
) -> bool:
    """
    True when a restore/replay would replace a newer store entitlement with an
    older transaction (expired monthly after a later yearly, historical
    restoreCompletedTransactions, etc.).
    """
    if _as_utc(new_expiry) >= _as_utc(existing.expires_at_utc):
        return False
    same_subscription = (existing.store_subscription_id or "") == (
        new_store_subscription_id or ""
    )
    # A refund of the current store subscription must still apply even if Apple
    # sends an earlier expiry/revocation timestamp.
    if new_status == "canceled" and same_subscription:
        return False
    return True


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


def upsert_google_play_subscription(
    session: Session,
    user_id: int,
    purchase_token: str,
    product_id: str = "premium",
    expires_at_utc: Optional[datetime] = None,
    status: str = "active",
    *,
    clear_revoke: bool = False,
) -> Subscription:
    """
    Create or update a Google Play subscription row for the user.
    Caller must commit. When called from POST /auth/subscription, expires_at_utc and status
    come from Google Play API verification. If expires_at_utc is None (e.g. tests), uses now + 31 days.

    Restore must not undo an admin revoke. A new purchase can pass clear_revoke=True.
    Restore must not let an older/expired transaction wipe a newer entitlement.
    """
    now = datetime.now(timezone.utc)
    expiry = expires_at_utc if expires_at_utc is not None else now + timedelta(days=31)
    existing = session.exec(
        select(Subscription).where(
            Subscription.user_id == user_id,
            Subscription.store == "google_play",
        )
    ).first()
    if existing:
        if not clear_revoke and _restore_payload_is_stale(
            existing,
            new_expiry=expiry,
            new_status=status,
            new_store_subscription_id=purchase_token,
        ):
            return existing
        existing.store_subscription_id = purchase_token
        existing.product_id = product_id
        existing.status = status
        existing.expires_at_utc = expiry
        if clear_revoke:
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
    *,
    clear_revoke: bool = False,
) -> Subscription:
    """
    Create or update an App Store subscription row for the user.
    Caller must commit. If expires_at_utc is None (e.g. tests), uses now + 31 days.

    Restore must not undo an admin revoke. A new purchase can pass clear_revoke=True.
    Restore must not let an older/expired transaction wipe a newer entitlement.
    """
    now = datetime.now(timezone.utc)
    expiry = expires_at_utc if expires_at_utc is not None else now + timedelta(days=31)
    existing = session.exec(
        select(Subscription).where(
            Subscription.user_id == user_id,
            Subscription.store == "app_store",
        )
    ).first()
    if existing:
        if not clear_revoke and _restore_payload_is_stale(
            existing,
            new_expiry=expiry,
            new_status=status,
            new_store_subscription_id=original_transaction_id,
        ):
            return existing
        existing.store_subscription_id = original_transaction_id
        existing.product_id = product_id
        existing.status = status
        existing.expires_at_utc = expiry
        if clear_revoke:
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
