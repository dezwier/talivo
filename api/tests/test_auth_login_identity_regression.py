"""Regression tests for auth login identity synchronization."""

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import User, UserAuthIdentity


def _create_password_user_without_identity(
    *,
    username: str,
    email: str,
    password: str = "password123",
) -> User:
    with Session(engine) as session:
        user = User(
            username=username,
            email=email,
            password=User.hash_password(password),
            lang_native="en",
            lang_learning="",
            leitner_interval_start=5,
            daily_goal=10,
        )
        session.add(user)
        session.commit()
        session.refresh(user)
        return user


def test_login_creates_missing_password_identity(client: TestClient):
    _create_password_user_without_identity(
        username="identity_missing_user",
        email="identity_missing_user@example.com",
    )

    response = client.post(
        "/api/v1/auth/login",
        json={"username": "identity_missing_user", "password": "password123"},
    )
    assert response.status_code == 200

    with Session(engine) as session:
        user = session.exec(
            select(User).where(User.username == "identity_missing_user")
        ).first()
        assert user is not None
        identities = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == user.id,
                UserAuthIdentity.provider == "password",
            )
        ).all()
        assert len(identities) == 1


def test_login_does_not_duplicate_existing_password_identity(client: TestClient):
    with Session(engine) as session:
        user = User(
            username="identity_existing_user",
            email="identity_existing_user@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="",
            leitner_interval_start=5,
            daily_goal=10,
        )
        session.add(user)
        session.commit()
        session.refresh(user)
        session.add(
            UserAuthIdentity(
                user_id=user.id,
                provider="password",
                provider_user_id=str(user.id),
            )
        )
        session.commit()

    response = client.post(
        "/api/v1/auth/login",
        json={"username": "identity_existing_user", "password": "password123"},
    )
    assert response.status_code == 200

    with Session(engine) as session:
        user = session.exec(
            select(User).where(User.username == "identity_existing_user")
        ).first()
        assert user is not None
        identities = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == user.id,
                UserAuthIdentity.provider == "password",
            )
        ).all()
        assert len(identities) == 1
