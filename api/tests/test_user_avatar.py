"""Profiles show one of the shared avatars (lfd_account), never an uploaded photo."""
from factories import bearer, make_user
from fastapi.testclient import TestClient
from lfd_account import AVATAR_IDS, fallback_avatar
from sqlmodel import Session

from app.core.database import engine
from app.models.models import User


def test_new_user_gets_their_fallback_avatar(client: TestClient, test_user, auth_headers):
    user, _ = test_user
    body = client.patch("/api/v1/auth/update-profile", json={}, headers=auth_headers).json()
    assert body["user"]["avatar"] == fallback_avatar(user.id)
    assert "image_url" not in body["user"]


def test_update_profile_saves_the_avatar(client: TestClient, test_user, auth_headers):
    user, _ = test_user
    response = client.patch("/api/v1/auth/update-profile", json={"avatar": "a07"}, headers=auth_headers)
    assert response.status_code == 200
    assert response.json()["user"]["avatar"] == "a07"
    with Session(engine) as session:
        assert session.get(User, user.id).avatar == "a07"


def test_update_profile_refuses_an_unknown_avatar(client: TestClient, test_user, auth_headers):
    user, _ = test_user
    for bad in ("a25", "a00", "https://example.com/me.jpg", ""):
        response = client.patch("/api/v1/auth/update-profile", json={"avatar": bad}, headers=auth_headers)
        assert response.status_code == 422, bad
    with Session(engine) as session:
        assert session.get(User, user.id).avatar is None


def test_other_users_carry_their_avatar(client: TestClient):
    chosen = make_user(prefix="chosen", avatar="a12")
    plain = make_user(prefix="plain")
    assert client.get(f"/api/v1/users/{chosen.id}").json()["avatar"] == "a12"
    public = client.get(f"/api/v1/users/{plain.id}").json()
    assert public["avatar"] == fallback_avatar(plain.id) and public["avatar"] in AVATAR_IDS
    assert "image_url" not in public


def test_reset_data_forgets_the_avatar(client: TestClient):
    user = make_user(prefix="reset", avatar="a03")
    assert client.delete("/api/v1/account/data", headers=bearer(user)).status_code in (200, 204)
    with Session(engine) as session:
        assert session.get(User, user.id).avatar is None


def test_profile_photo_upload_is_gone(client: TestClient, auth_headers):
    response = client.post(
        "/api/v1/auth/upload-profile-image",
        files={"file": ("me.jpg", b"\xff\xd8\xff", "image/jpeg")},
        headers=auth_headers,
    )
    assert response.status_code in (404, 405)
