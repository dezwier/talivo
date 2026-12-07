"""Talivo's App Check paths (app/core/app_check.py), with enforcement switched on."""
from fastapi import FastAPI
from fastapi.testclient import TestClient
from lfd_app_check import AppCheck

from app.core.app_check import app_check_options
from app.main import app as talivo_app


def _verify(token: str) -> dict:
    if token != "good":
        raise ValueError("bad token")
    return {"exp": 4_000_000_000}


def _client() -> TestClient:
    app = FastAPI()

    @app.api_route("/{path:path}", methods=["GET", "POST"])
    def anything(path: str):
        return {"ok": path}

    app.add_middleware(AppCheck, **app_check_options(), enforce_now=True, verify=_verify)
    return TestClient(app)


def test_talivo_app_has_app_check_in_report_mode():
    assert any(m.cls is AppCheck for m in talivo_app.user_middleware)


def test_enforced_paths_need_a_valid_token():
    client = _client()
    for path in ("/api/v1/lemma/generate", "/api/v1/lemma-audio/generate", "/api/v1/conversations/1/reply"):
        response = client.post(path)
        assert response.status_code == 403, path
        assert response.json()["code"] == "app_check_failed"
        assert client.post(path, headers={"X-Firebase-AppCheck": "bad"}).status_code == 403
        assert client.post(path, headers={"X-Firebase-AppCheck": "good"}).status_code == 200


def test_other_and_exempt_paths_stay_open():
    client = _client()
    for path in ("/api/v1/topics", "/api/v1/concept-image/upload/1", "/api/v1/feedback",
                 "/api/v1/admin/concepts", "/api/v1/internal/llm-usage", "/assets/1.jpg"):
        assert client.post(path).status_code == 200, path
