"""Firebase lazy migration must not bind or overwrite attacker-controlled accounts."""
from unittest.mock import MagicMock, patch

import pytest

from app.services import firebase_auth as firebase_auth_module


def test_ensure_firebase_uid_refuses_existing_email_without_linking():
    """Pre-existing Firebase emails must not be bound or password-reset."""
    email_already_exists = type("EmailAlreadyExistsError", (Exception,), {})
    existing = MagicMock()
    existing.uid = "attacker-firebase-uid"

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
        with pytest.raises(ValueError, match="refusing automatic link"):
            firebase_auth_module.ensure_firebase_uid_for_email_password(
                "victim@example.com", "victim-or-attacker-password"
            )

    fake_auth.update_user.assert_not_called()
    fake_auth.get_user_by_email.assert_not_called()


def test_update_profile_email_syncs_firebase(client, test_user):
    """Changing email for a Firebase-linked user must update Firebase Auth too."""
    user, headers = test_user
    from sqlmodel import Session, select

    from app.core.database import engine
    from app.models.models import User

    with Session(engine) as session:
        db_user = session.exec(select(User).where(User.id == user.id)).one()
        db_user.firebase_uid = "firebase-uid-sync"
        session.add(db_user)
        session.commit()
        current_email = db_user.email

    new_email = f"new-{current_email}"
    with patch(
        "app.api.v1.endpoints.auth_profile.update_firebase_user_email"
    ) as mock_update:
        response = client.patch(
            "/api/v1/auth/update-profile",
            headers=headers,
            json={"email": new_email},
        )

    assert response.status_code == 200
    assert response.json()["user"]["email"] == new_email
    mock_update.assert_called_once_with("firebase-uid-sync", new_email)