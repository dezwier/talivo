"""The floor under the card allowance: a per-user daily spend cap, answered with a 429."""
from factories import bearer, ensure_lang, make_user
from lfd_llm import UserLimitReached
from sqlmodel import Session

from app.core import llm
from app.core.database import engine


def test_every_user_has_a_daily_spend_cap(monkeypatch):
    monkeypatch.delenv("LLM_USER_DAILY_LIMIT_USD", raising=False)
    assert llm._user_cap() == {"user_daily_limit_usd": llm.USER_DAILY_LIMIT_USD}
    monkeypatch.setenv("LLM_USER_DAILY_LIMIT_USD", "1.5")
    assert llm._user_cap() == {}  # LLM.from_env reads the variable itself


def test_a_reached_cap_answers_429_not_500(client, monkeypatch):
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
    user = make_user(prefix="capped")

    def capped(*args, **kwargs):
        raise UserLimitReached("Daily AI limit reached.", retry_after=60)

    monkeypatch.setattr("app.api.v1.endpoints.lemma_generation.call_llm_json", capped)
    response = client.post(
        "/api/v1/lemma/generate-ipa", json={"phrase": "hello", "target_language": "en"}, headers=bearer(user)
    )
    assert response.status_code == 429
    assert response.json()["code"] == "ai_user_limit"


def test_a_lemma_request_has_bounded_text(client):
    user = make_user(prefix="long")
    response = client.post(
        "/api/v1/lemma/generate", json={"term": "x" * 501, "target_language": "en"}, headers=bearer(user)
    )
    assert response.status_code == 422
