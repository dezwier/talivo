"""Protected endpoints: valid token 200, missing token 401/403, bad token 401."""
from fastapi.testclient import TestClient

PROTECTED = "/api/v1/auth/push-preferences"


def test_protected_endpoint_with_valid_token_returns_200(client: TestClient, auth_headers: dict):
    assert client.get(PROTECTED, headers=auth_headers).status_code == 200


def test_protected_endpoint_without_token_returns_401_or_403(client: TestClient):
    assert client.get(PROTECTED).status_code in (401, 403)


def test_protected_endpoint_with_invalid_token_returns_401(client: TestClient):
    response = client.get(PROTECTED, headers={"Authorization": "Bearer invalid-token"})
    assert response.status_code == 401
