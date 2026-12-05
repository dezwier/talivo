"""Friends and blocks on the shared lfd-social: Talivo's notifications and public user JSON."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType

BASE = "/api/v1/user-relationships"


def _user(**kw) -> tuple[int, dict]:
    with Session(engine) as session:
        u = User(username=f"rel_{uuid.uuid4().hex[:8]}", email=f"{uuid.uuid4().hex[:8]}@example.com",
                 lang_native="en", lang_learning="", **kw)
        session.add(u)
        session.commit()
        session.refresh(u)
        return u.id, {"Authorization": f"Bearer {create_access_token(data={'sub': str(u.id)})}"}


def _notifications(user_id: int) -> list:
    with Session(engine) as session:
        return [n.type for n in session.exec(select(UserNotification).where(UserNotification.user_id == user_id))]


def test_friend_flow_notifications_and_list(client: TestClient):
    a, ha = _user()
    b, hb = _user()
    c, hc = _user(push_friend_requests_enabled=False)

    assert client.get(f"{BASE}/{a}", headers=ha).json()["relationship_type"] == "self"
    r = client.post(f"{BASE}/friend-request", json={"target_user_id": b}, headers=ha).json()
    assert (r["relationship_type"], r["action_user_id"]) == ("friend_pending", a)
    assert client.post(f"{BASE}/friend-request/{a}/accept", headers=hb).json()["relationship_type"] == "friend"
    assert _notifications(b) == [UserNotificationType.FRIEND_REQUEST_RECEIVED]
    assert _notifications(a) == [UserNotificationType.FRIEND_REQUEST_ACCEPTED]

    client.post(f"{BASE}/friend-request", json={"target_user_id": c}, headers=ha)
    assert _notifications(c) == []  # turned off
    assert client.get(f"{BASE}/friends/me", headers=ha).json() == [b]
    page = client.get(f"{BASE}/friends/me/list", params={"offset": 0, "limit": 5}, headers=ha).json()
    assert page["total"] == 1 and page["entries"][0]["user"]["id"] == b
    assert "email" not in page["entries"][0]["user"]


def test_block_and_account_deletion(client: TestClient):
    a, ha = _user()
    b, hb = _user()
    assert client.post(f"{BASE}/block", json={"target_user_id": b}, headers=ha).json()["relationship_type"] == "blocked"
    assert client.post(f"{BASE}/friend-request", json={"target_user_id": a}, headers=hb).status_code == 409
    assert client.post(f"{BASE}/unblock", json={"target_user_id": a}, headers=hb).status_code == 404
    assert client.delete("/api/v1/account", headers=ha).status_code in (200, 204)
    assert client.get(f"{BASE}/{a}", headers=hb).status_code == 404
