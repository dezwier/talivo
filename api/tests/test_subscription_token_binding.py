"""Subscription purchase tokens must bind to a single account."""
import pytest
from datetime import datetime, timezone, timedelta
from sqlmodel import Session, select

from app.core.database import engine
from app.core.exceptions import ConflictError
from app.models.models import User
from app.models.subscription import Subscription
from app.services.subscription_service import (
    is_user_subscriber,
    upsert_app_store_subscription,
    upsert_google_play_subscription,
)


@pytest.fixture
def db_session(client):
    with Session(engine) as session:
        yield session


def _create_user(session: Session, username: str, email: str) -> User:
    user = User(
        username=username,
        email=email,
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="",
    )
    session.add(user)
    session.commit()
    session.refresh(user)
    return user


def test_upsert_google_play_rejects_token_linked_to_other_user(db_session):
    session = db_session
    owner = _create_user(session, "gp_owner", "gp_owner@example.com")
    other = _create_user(session, "gp_other", "gp_other@example.com")
    token = "gp-purchase-token-shared"

    upsert_google_play_subscription(
        session,
        user_id=owner.id,
        purchase_token=token,
        status="active",
        expires_at_utc=datetime.now(timezone.utc) + timedelta(days=30),
    )
    session.commit()
    assert is_user_subscriber(session, owner.id) is True

    with pytest.raises(ConflictError, match="already linked"):
        upsert_google_play_subscription(
            session,
            user_id=other.id,
            purchase_token=token,
            status="active",
            expires_at_utc=datetime.now(timezone.utc) + timedelta(days=30),
        )
    session.rollback()
    assert is_user_subscriber(session, other.id) is False
    rows = session.exec(
        select(Subscription).where(
            Subscription.store == "google_play",
            Subscription.store_subscription_id == token,
        )
    ).all()
    assert len(rows) == 1
    assert rows[0].user_id == owner.id


def test_upsert_app_store_rejects_transaction_linked_to_other_user(db_session):
    session = db_session
    owner = _create_user(session, "as_owner", "as_owner@example.com")
    other = _create_user(session, "as_other", "as_other@example.com")
    tx_id = "original-tx-shared"

    upsert_app_store_subscription(
        session,
        user_id=owner.id,
        original_transaction_id=tx_id,
        status="active",
        expires_at_utc=datetime.now(timezone.utc) + timedelta(days=30),
    )
    session.commit()

    with pytest.raises(ConflictError, match="already linked"):
        upsert_app_store_subscription(
            session,
            user_id=other.id,
            original_transaction_id=tx_id,
            status="active",
            expires_at_utc=datetime.now(timezone.utc) + timedelta(days=30),
        )
    session.rollback()
    assert is_user_subscriber(session, other.id) is False


def test_upsert_google_play_same_user_can_refresh_same_token(db_session):
    session = db_session
    user = _create_user(session, "gp_refresh", "gp_refresh@example.com")
    token = "gp-purchase-token-refresh"
    first_expiry = datetime.now(timezone.utc) + timedelta(days=7)
    second_expiry = datetime.now(timezone.utc) + timedelta(days=30)

    sub1 = upsert_google_play_subscription(
        session,
        user_id=user.id,
        purchase_token=token,
        expires_at_utc=first_expiry,
        status="active",
    )
    session.commit()
    sub2 = upsert_google_play_subscription(
        session,
        user_id=user.id,
        purchase_token=token,
        expires_at_utc=second_expiry,
        status="active",
    )
    session.commit()
    assert sub1.id == sub2.id
    assert is_user_subscriber(session, user.id) is True
