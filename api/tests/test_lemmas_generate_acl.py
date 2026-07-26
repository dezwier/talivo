"""ACL regressions for POST /lemmas/generate (CreateConceptRequest path)."""

from __future__ import annotations

import uuid
from unittest.mock import AsyncMock

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Concept, Language
from tests.conftest import _create_user


@pytest.fixture
def _mock_enqueue(monkeypatch: pytest.MonkeyPatch):
    """Avoid Redis; record enqueue calls."""
    calls: list[dict] = []

    async def fake_enqueue(redis, **kwargs):
        job_id = f"job-{len(calls) + 1}"
        calls.append({"job_id": job_id, **kwargs})
        return job_id

    monkeypatch.setattr(
        "app.services.lemma_mutation_service.jq.enqueue_lemma_job",
        AsyncMock(side_effect=fake_enqueue),
    )
    return calls


def test_lemmas_generate_requires_auth(client: TestClient):
    r = client.post(
        "/api/v1/lemmas/generate",
        json={"term": "apple", "languages": ["en"]},
    )
    assert r.status_code in (401, 403)


def test_lemmas_generate_ignores_client_user_id_and_blocks_other_users_concept(
    client: TestClient,
    _mock_enqueue,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        victim = _create_user(
            session, username=f"victim_{suffix}", email=f"victim_{suffix}@ex.com"
        )
        attacker = _create_user(
            session, username=f"attacker_{suffix}", email=f"attacker_{suffix}@ex.com"
        )
        concept = Concept(
            user_id=victim.id, term=f"secret_term_{suffix}", description="x"
        )
        session.add(concept)
        session.commit()
        session.refresh(concept)
        victim_id = victim.id
        attacker_id = attacker.id
        term = concept.term

    headers = {
        "Authorization": f"Bearer {create_access_token(data={'sub': str(attacker_id)})}"
    }
    # Client tries to force victim's user_id (pre-fix trusted this).
    r = client.post(
        "/api/v1/lemmas/generate",
        json={
            "term": term,
            "user_id": victim_id,
            "languages": ["en"],
        },
        headers=headers,
    )
    # Must not enqueue against the victim concept.
    assert r.status_code in (403, 404)
    assert _mock_enqueue == []


def test_lemmas_generate_owner_can_enqueue(
    client: TestClient,
    test_user,
    _mock_enqueue,
):
    user, headers = test_user
    term = f"owned_term_{uuid.uuid4().hex[:8]}"
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
            session.commit()
        concept = Concept(user_id=user.id, term=term, description="mine")
        session.add(concept)
        session.commit()

    r = client.post(
        "/api/v1/lemmas/generate",
        json={"term": term, "user_id": 999999, "languages": ["fr"]},
        headers=headers,
    )
    assert r.status_code == 200, r.text
    body = r.json()
    assert body.get("job_ids")
    assert len(_mock_enqueue) >= 1
    assert all(c.get("concept_id") is not None for c in _mock_enqueue)
