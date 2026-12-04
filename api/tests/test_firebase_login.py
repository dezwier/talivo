"""POST /auth/firebase: uid identity, adoption, email_in_use, email sync."""
import uuid

import pytest
from fastapi.testclient import TestClient
from lfd_account import Claims
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import User
from conftest import _create_user

URL = "/api/v1/auth/firebase"


@pytest.fixture
def firebase(monkeypatch):
    """Stub Firebase Admin: set ``claims`` per test."""
    state = {"claims": None}

    def verify(_token):
        c = state["claims"]
        return Claims(uid=c["uid"], email=c["email"], email_verified=c["email_verified"],
                      name=c.get("name"), picture=c.get("picture"))

    monkeypatch.setattr("app.api.v1.endpoints.auth_login.verify_id_token", verify)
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


def _seed(email, uid=None):
    with Session(engine) as session:
        user = _create_user(session, f"u_{uuid.uuid4().hex[:8]}", email)
        user.firebase_uid = uid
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
