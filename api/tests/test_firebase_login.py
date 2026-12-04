"""POST /auth/firebase: uid identity, adoption, email_in_use, email sync, legacy unlink markers."""
import uuid

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import User
from conftest import _create_user

URL = "/api/v1/auth/firebase"


@pytest.fixture
def firebase(monkeypatch):
    """Stub Firebase Admin: set ``claims`` per test; ``unlinked`` records unlinks."""
    state = {"claims": None, "unlinked": [], "fail_unlink": False}

    def verify(_token):
        return dict(state["claims"])

    def unlink(uid, providers):
        if state["fail_unlink"]:
            raise ValueError("Firebase down")
        state["unlinked"].append((uid, list(providers)))

    monkeypatch.setattr("app.api.v1.endpoints.auth_login.verify_firebase_id_token", verify)
    monkeypatch.setattr("app.services.auth_service.providers.unlink_firebase_providers", unlink)
    return state


def _claims(uid, email, verified=True, provider="google", name=None):
    return {"uid": uid, "email": email, "email_verified": verified,
            "sign_in_provider": provider, "name": name, "picture": None}


def _get_user(**where):
    with Session(engine) as session:
        stmt = select(User)
        for key, value in where.items():
            stmt = stmt.where(getattr(User, key) == value)
        return session.exec(stmt).first()


def _seed(email, uid=None, unlinked=None):
    with Session(engine) as session:
        user = _create_user(session, f"u_{uuid.uuid4().hex[:8]}", email)
        user.firebase_uid = uid
        user.unlinked_firebase_providers = unlinked
        session.add(user)
        session.commit()
        return user.id


def test_new_uid_creates_user(client: TestClient, firebase):
    firebase["claims"] = _claims("uid-new", "new@example.com")
    response = client.post(URL, json={"id_token": "t"})
    assert response.status_code == 200
    assert response.json()["access_token"]
    assert _get_user(firebase_uid="uid-new").email == "new@example.com"


def test_pre_firebase_user_is_adopted_on_verified_email(client: TestClient, firebase):
    user_id = _seed("old@example.com")
    firebase["claims"] = _claims("uid-old", "old@example.com")
    response = client.post(URL, json={"id_token": "t"})
    assert response.status_code == 200
    assert response.json()["user"]["id"] == user_id
    assert _get_user(id=user_id).firebase_uid == "uid-old"


def test_unverified_email_of_existing_user_is_409(client: TestClient, firebase):
    _seed("taken@example.com")
    firebase["claims"] = _claims("uid-x", "taken@example.com", verified=False, provider="password")
    response = client.post(URL, json={"id_token": "t"})
    assert response.status_code == 409
    assert response.json()["detail"]["code"] == "email_in_use"


def test_email_of_other_firebase_user_is_409(client: TestClient, firebase):
    _seed("other@example.com", uid="uid-a")
    firebase["claims"] = _claims("uid-b", "other@example.com")
    response = client.post(URL, json={"id_token": "t"})
    assert response.status_code == 409


def test_verified_email_change_is_synced(client: TestClient, firebase):
    user_id = _seed("before@example.com", uid="uid-c")
    firebase["claims"] = _claims("uid-c", "after@example.com", provider="password")
    assert client.post(URL, json={"id_token": "t"}).status_code == 200
    assert _get_user(id=user_id).email == "after@example.com"


def test_unverified_email_change_is_not_synced(client: TestClient, firebase):
    user_id = _seed("keep@example.com", uid="uid-d")
    firebase["claims"] = _claims("uid-d", "new-unverified@example.com", verified=False)
    assert client.post(URL, json={"id_token": "t"}).status_code == 200
    assert _get_user(id=user_id).email == "keep@example.com"


def test_legacy_marker_becomes_firebase_unlink(client: TestClient, firebase):
    user_id = _seed("m@example.com", uid="uid-m", unlinked="apple,google")
    firebase["claims"] = _claims("uid-m", "m@example.com", provider="password")
    assert client.post(URL, json={"id_token": "t"}).status_code == 200
    assert firebase["unlinked"] == [("uid-m", ["apple", "google"])]
    assert _get_user(id=user_id).unlinked_firebase_providers is None


def test_signing_in_with_marked_provider_is_refused(client: TestClient, firebase):
    user_id = _seed("g@example.com", uid="uid-g", unlinked="google")
    firebase["claims"] = _claims("uid-g", "g@example.com", provider="google")
    response = client.post(URL, json={"id_token": "t"})
    assert response.status_code == 403
    assert response.json()["detail"]["code"] == "provider_disconnected"
    # Unlinked in Firebase, so the marker is gone and a later re-link works.
    assert _get_user(id=user_id).unlinked_firebase_providers is None


def test_marker_still_applies_when_firebase_is_down(client: TestClient, firebase):
    user_id = _seed("d@example.com", uid="uid-down", unlinked="google")
    firebase["fail_unlink"] = True
    firebase["claims"] = _claims("uid-down", "d@example.com", provider="google")
    assert client.post(URL, json={"id_token": "t"}).status_code == 403
    assert _get_user(id=user_id).unlinked_firebase_providers == "google"


def test_account_routes_delete(client: TestClient, auth_headers: dict, test_user, monkeypatch):
    monkeypatch.setattr("app.services.auth_service.firebase.delete_firebase_user", lambda uid: None)
    assert client.delete("/api/v1/account/data", headers=auth_headers).status_code == 204
    assert _get_user(id=test_user[0].id) is not None
    assert client.delete("/api/v1/account", headers=auth_headers).status_code == 204
    assert _get_user(id=test_user[0].id) is None
