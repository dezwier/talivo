"""Auth endpoint tests: login returns token, invalid credentials 401, protected endpoint with/without token."""
import pytest
from fastapi.testclient import TestClient


def test_login_returns_token_and_user(client: TestClient):
    """POST /api/v1/auth/login with valid credentials returns 200 and access_token."""
    # Register first (login requires existing user)
    client.post(
        "/api/v1/auth/register",
        json={
            "username": "loginuser",
            "email": "loginuser@example.com",
            "password": "password123",
            "native_language": "en",
            "learning_language": None,
            "full_name": None,
        },
    )
    response = client.post(
        "/api/v1/auth/login",
        json={"username": "loginuser", "password": "password123"},
    )
    assert response.status_code == 200
    data = response.json()
    assert "access_token" in data
    assert isinstance(data["access_token"], str)
    assert len(data["access_token"]) > 0
    assert "user" in data
    assert data["user"]["username"] == "loginuser"
    assert data["user"]["email"] == "loginuser@example.com"


def test_login_invalid_credentials_returns_401(client: TestClient):
    """POST /api/v1/auth/login with wrong password returns 401."""
    # Ensure user exists
    client.post(
        "/api/v1/auth/register",
        json={
            "username": "badpassuser",
            "email": "badpassuser@example.com",
            "password": "correct",
            "native_language": "en",
        },
    )
    response = client.post(
        "/api/v1/auth/login",
        json={"username": "badpassuser", "password": "wrongpassword"},
    )
    assert response.status_code == 401
    assert "detail" in response.json()


def test_login_nonexistent_user_returns_401(client: TestClient):
    """POST /api/v1/auth/login with unknown username returns 401."""
    response = client.post(
        "/api/v1/auth/login",
        json={"username": "nosuchuser", "password": "any"},
    )
    assert response.status_code == 401


def test_protected_endpoint_with_valid_token_returns_200(
    client: TestClient, auth_headers: dict
):
    """A protected endpoint (e.g. GET /api/v1/auth/linked-accounts) with valid token returns 200."""
    response = client.get("/api/v1/auth/linked-accounts", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert "providers" in data


def test_protected_endpoint_without_token_returns_401_or_403(client: TestClient):
    """Protected endpoint without Authorization header returns 401 or 403 (FastAPI HTTPBearer can return 403 when header missing)."""
    response = client.get("/api/v1/auth/linked-accounts")
    assert response.status_code in (401, 403)


def test_protected_endpoint_with_invalid_token_returns_401(client: TestClient):
    """Protected endpoint with invalid Bearer token returns 401."""
    response = client.get(
        "/api/v1/auth/linked-accounts",
        headers={"Authorization": "Bearer invalid-token"},
    )
    assert response.status_code == 401
