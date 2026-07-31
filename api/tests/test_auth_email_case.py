"""Registration must treat emails as case-insensitive; Firebase lazy-link must not reset passwords."""
from unittest.mock import MagicMock, patch

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import User
from app.services import firebase_auth as firebase_auth_module


def test_register_rejects_case_variant_email(client: TestClient):
    first = client.post(
        "/api/v1/auth/register",
        json={
            "username": "casevictim",
            "email": "victim@example.com",
            "password": "password123",
            "native_language": "en",
        },
    )
    assert first.status_code == 201
    assert first.json()["user"]["email"] == "victim@example.com"

    second = client.post(
        "/api/v1/auth/register",
        json={
            "username": "caseattacker",
            "email": "Victim@example.com",
            "password": "attacker-pass",
            "native_language": "en",
        },
    )
    assert second.status_code == 400
    assert second.json()["detail"] == "Email already exists"


def test_register_stores_normalized_lowercase_email(client: TestClient):
    response = client.post(
        "/api/v1/auth/register",
        json={
            "username": "mixedcaseuser",
            "email": "Mixed.Case@Example.COM",
            "password": "password123",
            "native_language": "en",
        },
    )
    assert response.status_code == 201
    assert response.json()["user"]["email"] == "mixed.case@example.com"
    with Session(engine) as session:
        user = session.exec(select(User).where(User.username == "mixedcaseuser")).one()
        assert user.email == "mixed.case@example.com"


def test_ensure_firebase_uid_does_not_overwrite_existing_password():
    """Existing Firebase users must keep their password on lazy migration."""
    email_already_exists = type("EmailAlreadyExistsError", (Exception,), {})
    existing = MagicMock()
    existing.uid = "firebase-uid-existing"

    fake_auth = MagicMock()
    fake_auth.EmailAlreadyExistsError = email_already_exists
    fake_auth.create_user.side_effect = email_already_exists()
    fake_auth.get_user_by_email.return_value = existing

    fake_firebase_admin = MagicMock()
    fake_firebase_admin.auth = fake_auth

    with (
        patch.object(firebase_auth_module, "_get_firebase_app"),
        patch.dict(
            "sys.modules",
            {
                "firebase_admin": fake_firebase_admin,
                "firebase_admin.auth": fake_auth,
            },
        ),
    ):
        uid = firebase_auth_module.ensure_firebase_uid_for_email_password(
            "victim@example.com", "attacker-password"
        )

    assert uid == "firebase-uid-existing"
    fake_auth.update_user.assert_not_called()
