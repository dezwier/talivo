"""Admin gateway key: private.learnfromdata.ai acts as one admin after its own Google sign-in."""
import uuid

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.models import User

KEY = "gateway-test-key-0123456789"


def _user(is_admin: bool) -> User:
    tag = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = User(
            username=f"gw_{tag}",
            email=f"gw_{tag}@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="",
            is_admin=is_admin,
        )
        session.add(user)
        session.commit()
        session.refresh(user)
        return user


@pytest.fixture
def gateway(monkeypatch):
    admin = _user(is_admin=True)
    monkeypatch.setattr(settings, "admin_gateway_key", KEY)
    monkeypatch.setattr(settings, "admin_gateway_user_email", admin.email.upper())
    return admin


def test_gateway_key_acts_as_the_configured_admin(client: TestClient, gateway):
    r = client.get("/api/v1/admin/ops", headers={"X-Admin-Gateway-Key": KEY})
    assert r.status_code == 200


@pytest.mark.parametrize("sent", ["wrong", "", KEY + "x"])
def test_wrong_gateway_key_is_refused(client: TestClient, gateway, sent):
    assert client.get("/api/v1/admin/ops", headers={"X-Admin-Gateway-Key": sent}).status_code == 401


def test_gateway_disabled_without_key(client: TestClient, gateway, monkeypatch):
    monkeypatch.setattr(settings, "admin_gateway_key", "")
    assert client.get("/api/v1/admin/ops", headers={"X-Admin-Gateway-Key": ""}).status_code == 401


def test_gateway_user_must_be_admin(client: TestClient, monkeypatch):
    plain = _user(is_admin=False)
    monkeypatch.setattr(settings, "admin_gateway_key", KEY)
    monkeypatch.setattr(settings, "admin_gateway_user_email", plain.email)
    assert client.get("/api/v1/admin/ops", headers={"X-Admin-Gateway-Key": KEY}).status_code == 401


def test_without_any_credentials_still_401(client: TestClient, gateway):
    r = client.get("/api/v1/admin/ops")
    assert r.status_code == 401 and r.json()["detail"] == "Not authenticated"
