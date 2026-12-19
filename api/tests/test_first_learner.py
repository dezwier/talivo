"""GET /users/me/first-learner: the user's languages and pair nobody else has yet."""

from factories import bearer, make_user
from fastapi.testclient import TestClient


def _get(client: TestClient, user) -> dict:
    response = client.get("/api/v1/users/me/first-learner", headers=bearer(user))
    assert response.status_code == 200
    return response.json()


def test_alone_with_both_languages_and_the_pair(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="sa")
    assert _get(client, me) == {"languages": ["eu", "sa"], "pair": True}


def test_a_language_someone_else_has_in_either_role_is_not_first(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="sa")
    make_user(lang_native="sa", lang_learning="en")
    assert _get(client, me) == {"languages": ["eu"], "pair": True}


def test_the_same_pair_elsewhere_is_not_first(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="sa")
    make_user(lang_native="EU", lang_learning="sa")
    assert _get(client, me) == {"languages": [], "pair": False}


def test_no_learning_language_no_pair(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="")
    assert _get(client, me) == {"languages": ["eu"], "pair": False}


def test_needs_sign_in(client: TestClient):
    assert client.get("/api/v1/users/me/first-learner").status_code in (401, 403)
