"""Subscription service: is_user_subscriber, get_subscriber_user_ids, active_subscriber_subquery."""
from datetime import datetime, timedelta, timezone

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.models.models import User
from app.models.subscription import Subscription
from app.services.subscription_service import (
    active_subscriber_subquery,
    get_subscriber_user_ids,
    is_user_subscriber,
    subscriptions,
)


def upsert_app_store_subscription(session, *, user_id, original_transaction_id, **kwargs):
    return subscriptions.upsert(session, user_id, "app_store", original_transaction_id, **kwargs)


@pytest.fixture
def db_session(client):
    """Ensure DB is initialized (client triggers init_db); yield a session."""
    with Session(engine) as session:
        yield session


def _create_user(session: Session, username: str, email: str) -> User:
    """Create a user. Caller must commit."""
    user = User(
        username=username,
        email=email,
        lang_native="en",
        lang_learning="",
    )
    session.add(user)
    session.commit()
    session.refresh(user)
    return user


def test_is_user_subscriber_false_when_no_subscription(db_session):
    """User with no subscription row is not a subscriber."""
    session = db_session
    user = _create_user(session, "nosub_user", "nosub@example.com")
    assert is_user_subscriber(session, user.id) is False


def test_is_user_subscriber_true_when_active_subscription(db_session):
    """User with active subscription and future expiry is a subscriber."""
    session = db_session
    user = _create_user(session, "sub_user", "sub@example.com")
    expires = datetime.now(timezone.utc) + timedelta(days=30)
    session.add(
        Subscription(
            user_id=user.id,
            store="legacy",
            store_subscription_id=f"legacy-{user.id}",
            product_id="premium",
            status="active",
            expires_at_utc=expires,
        )
    )
    session.commit()
    assert is_user_subscriber(session, user.id) is True


def test_is_user_subscriber_false_when_expired(db_session):
    """User with expired subscription is not a subscriber."""
    session = db_session
    user = _create_user(session, "expired_user", "expired@example.com")
    past = datetime.now(timezone.utc) - timedelta(days=1)
    session.add(
        Subscription(
            user_id=user.id,
            store="legacy",
            store_subscription_id=f"legacy-{user.id}",
            product_id="premium",
            status="expired",
            expires_at_utc=past,
        )
    )
    session.commit()
    assert is_user_subscriber(session, user.id) is False


def test_get_subscriber_user_ids_batch(db_session):
    """get_subscriber_user_ids returns only user_ids with active subscription."""
    session = db_session
    u1 = _create_user(session, "batch1", "batch1@example.com")
    u2 = _create_user(session, "batch2", "batch2@example.com")
    u3 = _create_user(session, "batch3", "batch3@example.com")
    expires = datetime.now(timezone.utc) + timedelta(days=30)
    session.add(
        Subscription(
            user_id=u2.id,
            store="legacy",
            store_subscription_id=f"legacy-{u2.id}",
            product_id="premium",
            status="active",
            expires_at_utc=expires,
        )
    )
    session.commit()
    ids = get_subscriber_user_ids(session, [u1.id, u2.id, u3.id])
    assert ids == {u2.id}


def test_active_subscriber_subquery_returns_select(db_session):
    """active_subscriber_subquery returns a select usable in .where(User.id.in_(...))."""
    subq = active_subscriber_subquery()
    assert subq is not None
    session = db_session
    result = session.exec(subq).all()
    assert isinstance(result, list)


def test_upsert_app_store_subscription_updates_existing_row(db_session):
    """App Store upsert should keep one row per user/store and update it."""
    session = db_session
    user = _create_user(session, "apple_sub_user", "apple_sub@example.com")

    first_expiry = datetime.now(timezone.utc) + timedelta(days=7)
    sub1 = upsert_app_store_subscription(
        session,
        user_id=user.id,
        original_transaction_id="tx-1",
        product_id="premium_monthly",
        expires_at_utc=first_expiry,
        status="active",
    )
    session.commit()
    session.refresh(sub1)

    second_expiry = datetime.now(timezone.utc) + timedelta(days=30)
    sub2 = upsert_app_store_subscription(
        session,
        user_id=user.id,
        original_transaction_id="tx-2",
        product_id="premium_monthly",
        expires_at_utc=second_expiry,
        status="active",
    )
    session.commit()
    session.refresh(sub2)

    assert sub1.id == sub2.id
    assert sub2.store == "app_store"
    assert sub2.store_subscription_id == "tx-2"


def test_upsert_app_store_restore_does_not_clear_admin_revoke(db_session):
    """Restore/upsert without clear_revoke must leave an admin revoke in place."""
    session = db_session
    user = _create_user(session, "revoked_apple_user", "revoked_apple@example.com")
    expires = datetime.now(timezone.utc) + timedelta(days=30)
    sub = upsert_app_store_subscription(
        session,
        user_id=user.id,
        original_transaction_id="tx-revoked",
        product_id="talivo_premium_monthly",
        expires_at_utc=expires,
        status="active",
    )
    session.commit()
    now = datetime.now(timezone.utc)
    sub.revoked_at_utc = now
    session.add(sub)
    session.commit()

    restored = upsert_app_store_subscription(
        session,
        user_id=user.id,
        original_transaction_id="tx-revoked",
        product_id="talivo_premium_monthly",
        expires_at_utc=expires,
        status="active",
    )
    session.commit()
    session.refresh(restored)
    assert restored.revoked_at_utc is not None
    assert is_user_subscriber(session, user.id) is False

    purchased = upsert_app_store_subscription(
        session,
        user_id=user.id,
        original_transaction_id="tx-revoked",
        product_id="talivo_premium_monthly",
        expires_at_utc=expires,
        status="active",
        clear_revoke=True,
    )
    session.commit()
    session.refresh(purchased)
    assert purchased.revoked_at_utc is None
    assert is_user_subscriber(session, user.id) is True
