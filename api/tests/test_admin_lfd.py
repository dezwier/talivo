"""The shared admin pages (lfd-admin): Users and Ops, through the admin gateway key."""
import uuid

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.models import User

KEY = "gateway-test-key-lfd-0123456789"


def _user(**fields) -> User:
    tag = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = User(
            username=f"lfd_{tag}",
            email=f"lfd_{tag}@example.com",
            lang_native=fields.pop("lang_native", "en"),
            lang_learning=fields.pop("lang_learning", ""),
            **fields,
        )
        session.add(user)
        session.commit()
        session.refresh(user)
        return user


@pytest.fixture
def gateway(client: TestClient, monkeypatch):
    admin = _user(is_admin=True)
    monkeypatch.setattr(settings, "admin_gateway_key", KEY)
    monkeypatch.setattr(settings, "admin_gateway_user_email", admin.email)
    client.headers["X-Admin-Gateway-Key"] = KEY
    return admin


def test_only_the_gateway_gets_in(client: TestClient, auth_headers: dict, monkeypatch):
    monkeypatch.setattr(settings, "admin_gateway_key", KEY)
    assert client.get("/api/v1/admin/lfd/users", headers=auth_headers).status_code == 401
    assert client.get("/api/v1/admin/lfd/users", headers={"X-Admin-Gateway-Key": "wrong"}).status_code == 401


def test_users_with_talivos_columns(client: TestClient, gateway):
    learner = _user(lang_native="nl", lang_learning="fr", daily_goal=15)
    body = client.get("/api/v1/admin/lfd/users", params={"search": learner.email}).json()
    assert body["total"] == 1
    item = body["items"][0]
    assert item["id"] == learner.id and item["name"] == learner.username
    assert item["is_premium"] is False
    assert item["columns"]["Native"] == "nl" and item["columns"]["Learning"] == "fr"
    assert item["columns"]["Daily goal"] == 15
    assert "Native" in body["columns"]


def test_users_over_time(client: TestClient, gateway):
    body = client.get("/api/v1/admin/lfd/users/over-time", params={"days": 30}).json()
    assert len(body["buckets"]) == 30 and sum(b["count"] for b in body["buckets"]) >= 1
    assert body["before"] >= 0


def test_make_admin_and_delete(client: TestClient, gateway):
    learner = _user()
    assert client.patch(f"/api/v1/admin/lfd/users/{learner.id}", json={"is_admin": True}).json()["is_admin"] is True
    assert client.delete(f"/api/v1/admin/lfd/users/{learner.id}").status_code == 204
    with Session(engine) as session:
        assert session.get(User, learner.id) is None
    assert client.delete(f"/api/v1/admin/lfd/users/{gateway.id}").status_code == 400


def test_ops_shows_queue_scheduled_jobs_and_talivos_figures(client: TestClient, gateway):
    body = client.get("/api/v1/admin/lfd/ops").json()
    assert isinstance(body["queue"], dict)
    assert {"trophies"} <= {job["id"] for job in body["scheduled"]}
    labels = [f["label"] for f in body["figures"]]
    assert "Database connections" in labels
