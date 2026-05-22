"""Admin user list and delete endpoints."""
import uuid

from sqlmodel import Session, select, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import User, Language
from app.services.user_service import delete_user_account
from fastapi.testclient import TestClient


def _admin_headers(session: Session) -> tuple[dict, int]:
    admin = User(
        username=f"admin_users_{uuid.uuid4().hex[:8]}",
        email=f"admin_users_{uuid.uuid4().hex[:8]}@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="",
        is_admin=True,
    )
    session.add(admin)
    session.commit()
    session.refresh(admin)
    token = create_access_token(data={"sub": str(admin.id)})
    return {"Authorization": f"Bearer {token}"}, admin.id


def test_admin_users_list_requires_admin(client: TestClient, auth_headers: dict):
    response = client.get("/api/v1/admin/users", headers=auth_headers)
    assert response.status_code == 403


def test_admin_users_list_filters_and_sort(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        headers, _admin_id = _admin_headers(session)

        user_a = User(
            username=f"alpha_{suffix}",
            email=f"alpha_{suffix}@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="fr",
            is_admin=False,
        )
        user_b = User(
            username=f"beta_{suffix}",
            email=f"beta_{suffix}@example.com",
            password=User.hash_password("password123"),
            lang_native="nl",
            lang_learning="en",
            is_admin=True,
        )
        session.add(user_a)
        session.add(user_b)
        session.commit()
        user_a_id = user_a.id
        user_b_id = user_b.id

    response = client.get(
        "/api/v1/admin/users",
        params={
            "native_language": "en",
            "sort_by": "username",
            "sort_dir": "asc",
            "search": suffix,
            "limit": 50,
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    ids = [item["id"] for item in data["items"]]
    assert user_a_id in ids
    assert user_b_id not in ids
    assert data["total"] >= 1

    response_desc = client.get(
        "/api/v1/admin/users",
        params={"search": suffix, "sort_by": "username", "sort_dir": "desc"},
        headers=headers,
    )
    assert response_desc.status_code == 200
    items = response_desc.json()["items"]
    usernames = [item["username"] for item in items if suffix in item["username"]]
    assert usernames == sorted(usernames, reverse=True)


def test_admin_delete_user_reuses_account_deletion(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        headers, admin_id = _admin_headers(session)
        target = User(
            username=f"del_target_{suffix}",
            email=f"del_target_{suffix}@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="",
        )
        session.add(target)
        session.commit()
        target_id = target.id

    response = client.delete(
        f"/api/v1/admin/users/{target_id}",
        headers=headers,
    )
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(User, target_id) is None

    # Cannot delete own admin account
    self_delete = client.delete(f"/api/v1/admin/users/{admin_id}", headers=headers)
    assert self_delete.status_code == 400


def test_admin_delete_user_not_found(client: TestClient):
    with Session(engine) as session:
        headers, _ = _admin_headers(session)
    response = client.delete("/api/v1/admin/users/999999999", headers=headers)
    assert response.status_code == 404


def test_admin_update_user_fields(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        headers, _admin_id = _admin_headers(session)
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
            session.commit()
        target = User(
            username=f"edit_target_{suffix}",
            email=f"edit_target_{suffix}@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="",
            full_name="Before Name",
        )
        session.add(target)
        session.commit()
        target_id = target.id

    response = client.patch(
        f"/api/v1/admin/users/{target_id}",
        json={
            "username": f"edited_{suffix}",
            "email": f"edited_{suffix}@example.com",
            "full_name": "After Name",
            "lang_native": "en",
            "lang_learning": "fr",
            "is_admin": True,
            "is_subscriber": True,
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["username"] == f"edited_{suffix}"
    assert data["email"] == f"edited_{suffix}@example.com"
    assert data["full_name"] == "After Name"
    assert data["lang_learning"] == "fr"
    assert data["is_admin"] is True
    assert data["is_subscriber"] is True

    with Session(engine) as session:
        user = session.get(User, target_id)
        assert user is not None
        assert user.username == f"edited_{suffix}"
        assert user.is_admin is True


def test_admin_update_user_duplicate_username(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        headers, _ = _admin_headers(session)
        taken = User(
            username=f"taken_{suffix}",
            email=f"taken_{suffix}@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="",
        )
        target = User(
            username=f"other_{suffix}",
            email=f"other_{suffix}@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="",
        )
        session.add(taken)
        session.add(target)
        session.commit()
        target_id = target.id

    response = client.patch(
        f"/api/v1/admin/users/{target_id}",
        json={"username": f"taken_{suffix}"},
        headers=headers,
    )
    assert response.status_code == 400
    assert "Username already exists" in response.json()["detail"]


def test_admin_update_user_cannot_demote_self(client: TestClient):
    with Session(engine) as session:
        headers, admin_id = _admin_headers(session)

    response = client.patch(
        f"/api/v1/admin/users/{admin_id}",
        json={"is_admin": False},
        headers=headers,
    )
    assert response.status_code == 400
    assert "Cannot remove admin" in response.json()["detail"]
