"""Card setup pipeline: status endpoint and quota-on-complete."""
from unittest.mock import patch

import pytest
from factories import ensure_lang
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.services.card_setup_service import (
    GB_STATUS_SKIPPED,
    _finish_setup,
    _new_setup,
    _save_setup,
    register_card_setup,
)
from app.services.concept_service import (
    get_daily_concept_creation_count,
)


@pytest.fixture
def nl_language(client):
    with Session(engine) as session:
        ensure_lang(session, "nl", "Dutch")


def test_create_concept_does_not_consume_quota_until_setup(
    client: TestClient, auth_headers: dict, nl_language
):
    """POST generate-only checks limit but does not log quota until card setup succeeds."""
    before = client.get("/api/v1/concepts/daily-quota", headers=auth_headers)
    assert before.status_code == 200
    created_before = before.json()["created_today"]

    resp = client.post(
        "/api/v1/concepts/generate-only",
        json={"term": "Quota pending card", "description": None, "topic_ids": None},
        headers=auth_headers,
    )
    assert resp.status_code == 201
    assert resp.json()["cards_created_today"] == created_before

    after = client.get("/api/v1/concepts/daily-quota", headers=auth_headers)
    assert after.json()["created_today"] == created_before


@pytest.mark.asyncio
async def test_finish_setup_logs_quota_once(test_user, nl_language):
    """_finish_setup logs one ConceptCreationLog when setup succeeds, also when two workers finish it."""
    user, _headers = test_user
    user_id = user.id
    with Session(engine) as session:
        before = get_daily_concept_creation_count(session, user_id)

    setup = _new_setup(
        concept_id=999001,
        user_id=user_id,
        lemma_jobs={"en": "job-1"},
        languages=["en"],
        charge_quota_on_success=True,
    )
    setup["gb_status"] = GB_STATUS_SKIPPED
    await _save_setup(999001, setup)
    # Two workers finishing the last jobs together each hold a copy loaded before either finished.
    stale_copy = dict(setup)
    await _finish_setup(999001, setup, succeeded=True)
    await _finish_setup(999001, stale_copy, succeeded=True)

    with Session(engine) as session:
        after = get_daily_concept_creation_count(session, user_id)
    assert after == before + 1


def test_card_setup_status_endpoint_404_without_setup(
    client: TestClient, auth_headers: dict, nl_language
):
    resp = client.post(
        "/api/v1/concepts/generate-only",
        json={"term": "No setup yet", "description": None, "topic_ids": None},
        headers=auth_headers,
    )
    assert resp.status_code == 201
    concept_id = resp.json()["concept"]["id"]

    status_resp = client.get(
        f"/api/v1/concepts/{concept_id}/card-setup-status",
        headers=auth_headers,
    )
    assert status_resp.status_code == 404


@pytest.mark.asyncio
async def test_card_setup_status_returns_progress(
    client: TestClient, test_user, auth_headers: dict, nl_language
):
    resp = client.post(
        "/api/v1/concepts/generate-only",
        json={"term": "Setup status card", "description": None, "topic_ids": None},
        headers=auth_headers,
    )
    assert resp.status_code == 201
    concept_id = resp.json()["concept"]["id"]
    user, _headers = test_user
    user_id = user.id

    await register_card_setup(
        concept_id=concept_id,
        user_id=user_id,
        lemma_job_entries=[("fake-job-en", "en"), ("fake-job-nl", "nl")],
        charge_quota_on_success=True,
    )

    with patch(
        "app.services.card_setup_service._lemma_status_for_lang",
        side_effect=["completed", "pending"],
    ):
        status_resp = client.get(
            f"/api/v1/concepts/{concept_id}/card-setup-status",
            headers=auth_headers,
        )
    assert status_resp.status_code == 200
    body = status_resp.json()
    assert body["concept_id"] == concept_id
    assert body["lemmas"]["en"] == "completed"
    assert body["lemmas"]["nl"] == "pending"
    assert body["setup_complete"] is False
