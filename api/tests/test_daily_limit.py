"""Daily concept creation limit: daily-quota endpoint and 403 when over limit."""
import uuid
from datetime import datetime

from factories import ensure_lang, ensure_script, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.config import ADMIN_EFFECTIVE_DAILY_QUOTA
from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Concept, User
from app.services.platform_config import PlatformConfigKey, get_int


def test_get_daily_quota_returns_remaining(client: TestClient, auth_headers: dict):
    """GET /api/v1/concepts/daily-quota returns limit and remaining_today."""
    response = client.get("/api/v1/concepts/daily-quota", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert data["limit"] == get_int(PlatformConfigKey.DAILY_LIMIT_FREE)
    assert data["created_today"] >= 0
    assert data["remaining_today"] == data["limit"] - data["created_today"]


def test_create_concept_over_daily_limit_returns_403(
    client: TestClient, test_user, auth_headers: dict
):
    """After daily_limit_free completed card setups (quota logs), next create returns 403."""
    from app.services.concept_service import log_concept_creation_for_quota

    limit = get_int(PlatformConfigKey.DAILY_LIMIT_FREE)
    user, _headers = test_user
    user_id = user.id
    with Session(engine) as session:
        for _ in range(limit):
            log_concept_creation_for_quota(session, user_id)
        session.commit()

    resp = client.post(
        "/api/v1/concepts/generate-only",
        json={"term": "Over limit", "description": None, "topic_ids": None},
        headers=auth_headers,
    )
    assert resp.status_code == 403
    data = resp.json()
    assert "detail" in data
    assert "Daily limit" in str(data["detail"]) or "limit" in str(data["detail"]).lower()


def test_admin_daily_quota_returns_large_limit(client: TestClient, test_user):
    """Admins see an effective-unlimited daily quota in GET /concepts/daily-quota."""
    user, headers = test_user
    with Session(engine) as session:
        dbu = session.get(User, user.id)
        assert dbu is not None
        dbu.is_admin = True
        session.add(dbu)
        session.commit()
    response = client.get("/api/v1/concepts/daily-quota", headers=headers)
    assert response.status_code == 200
    data = response.json()
    assert data["limit"] == ADMIN_EFFECTIVE_DAILY_QUOTA
    assert data["remaining_today"] == ADMIN_EFFECTIVE_DAILY_QUOTA - data["created_today"]

    gb = client.get("/api/v1/grammar-breakdown/daily-quota", headers=headers)
    assert gb.status_code == 200
    gbj = gb.json()
    assert gbj["limit"] == ADMIN_EFFECTIVE_DAILY_QUOTA


def test_admin_create_concept_beyond_normal_daily_cap(client: TestClient, test_user):
    """Admins can create more concepts per day than daily_limit_free."""
    user, headers = test_user
    with Session(engine) as session:
        dbu = session.get(User, user.id)
        assert dbu is not None
        dbu.is_admin = True
        session.add(dbu)
        session.commit()
    n = get_int(PlatformConfigKey.DAILY_LIMIT_FREE) + 3
    for i in range(n):
        suffix = uuid.uuid4().hex[:8]
        resp = client.post(
            "/api/v1/concepts/generate-only",
            json={
                "term": f"admincap{i}_{suffix}",
                "description": None,
                "topic_ids": None,
            },
            headers=headers,
        )
        assert resp.status_code == 201, resp.text


def test_stranger_cannot_post_lemma_on_foreign_concept_admin_can(client: TestClient):
    """Non-owner gets 403 on POST /lemmas; admin can create a lemma on another user's concept."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        ensure_lang(session, "nl", "Dutch")
        ensure_script(session, "nl")

        owner = make_user(session, prefix="owner")
        stranger = make_user(session, prefix="stranger")
        admin = make_user(session, prefix="admin")
        admin.is_admin = True
        session.add(admin)
        concept = Concept(user_id=owner.id, term=f"foreign_{suffix}")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        concept_id = int(concept.id)
        stranger_id = int(stranger.id)
        admin_id = int(admin.id)

    stranger_token = create_access_token(data={"sub": str(stranger_id)})
    admin_token = create_access_token(data={"sub": str(admin_id)})
    stranger_headers = {"Authorization": f"Bearer {stranger_token}"}
    admin_headers = {"Authorization": f"Bearer {admin_token}"}

    body = {
        "concept_id": concept_id,
        "language_code": "nl",
        "translation": "Hallo",
        "script_texts": [{"script_code": "latin", "text": "Hallo"}],
    }
    r403 = client.post("/api/v1/lemmas", json=body, headers=stranger_headers)
    assert r403.status_code == 403

    r201 = client.post("/api/v1/lemmas", json=body, headers=admin_headers)
    assert r201.status_code == 201, r201.text
    data = r201.json()
    assert data["concept_id"] == concept_id
    assert data["language_code"] == "nl"


def _create_card(client: TestClient, headers: dict, term: str):
    return client.post(
        "/api/v1/concepts/generate-only",
        json={"term": term, "description": None, "topic_ids": None},
        headers=headers,
    )


def test_cards_under_way_count_towards_the_daily_limit(client: TestClient, test_user, auth_headers: dict):
    """A card is charged when its setup succeeds; until then it holds its unit, so a user cannot
    start any number of cards while the day's count still reads zero."""
    limit = get_int(PlatformConfigKey.DAILY_LIMIT_FREE)
    for i in range(limit):
        assert _create_card(client, auth_headers, f"under way {i}").status_code == 201
    assert _create_card(client, auth_headers, "one too many").status_code == 403


def test_batch_generation_for_more_cards_than_the_limit_is_refused(
    client: TestClient, test_user, auth_headers: dict
):
    from unittest.mock import AsyncMock, patch

    user, _ = test_user
    limit = get_int(PlatformConfigKey.DAILY_LIMIT_FREE)
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        # Older cards: one made a moment ago would itself count as under way.
        concepts = [
            Concept(user_id=user.id, term=f"batch {i}", created_at=datetime(2026, 1, 1))
            for i in range(limit + 1)
        ]
        session.add_all(concepts)
        session.commit()
        concept_ids = [concept.id for concept in concepts]

    with patch(
        "app.services.lemma_service.batch_generation.jq.enqueue_lemma_job",
        new_callable=AsyncMock,
        return_value="job",
    ) as enqueue:
        over = client.post(
            "/api/v1/lemmas/generate",
            json={"concept_ids": concept_ids, "languages": ["en"]},
            headers=auth_headers,
        )
        assert over.status_code == 403, over.text
        assert enqueue.await_count == 0

        # The same card and language named twice: one job.
        within = client.post(
            "/api/v1/lemmas/generate",
            json={"concept_ids": [concept_ids[0], concept_ids[0]], "languages": ["en", "EN"]},
            headers=auth_headers,
        )
        assert within.status_code == 200, within.text
        assert enqueue.await_count == 1
