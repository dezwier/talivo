"""Regressions: lemma-audio write ACL and flashcard export quota timing."""

from __future__ import annotations

import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Concept, Lemma
from app.services.audio_service import get_audio_file_path
from app.services.concept_service import get_weekly_export_count
from tests.conftest import _create_user


def _make_lemma(session: Session, owner_id: int, term_suffix: str) -> tuple[int, int]:
    concept = Concept(user_id=owner_id, term=f"aud_{term_suffix}")
    session.add(concept)
    session.flush()
    lemma = Lemma(
        concept_id=concept.id,
        language_code="en",
        entry_kind="word",
        description="d",
        status="active",
        source="test",
    )
    session.add(lemma)
    session.commit()
    session.refresh(concept)
    session.refresh(lemma)
    return concept.id, lemma.id


def test_lemma_audio_force_generate_requires_auth(client: TestClient, test_user):
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        _, lid = _make_lemma(session, user.id, suffix)

    path = get_audio_file_path(lid)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"existing-mp3")

    r = client.post(
        "/api/v1/lemma-audio/generate",
        json={"lemma_id": lid, "force": True, "term": "malicious overwrite"},
    )
    assert r.status_code in (401, 403)
    assert path.read_bytes() == b"existing-mp3"


def test_lemma_audio_force_generate_forbidden_for_non_editor(
    client: TestClient, test_user
):
    owner, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        attacker = _create_user(
            session, f"aud_atk_{suffix}", f"aud_atk_{suffix}@example.com"
        )
        _, lid = _make_lemma(session, owner.id, suffix)
        attacker_headers = {
            "Authorization": f"Bearer {create_access_token(data={'sub': str(attacker.id)})}"
        }

    path = get_audio_file_path(lid)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"existing-mp3")

    r = client.post(
        "/api/v1/lemma-audio/generate",
        headers=attacker_headers,
        json={"lemma_id": lid, "force": True, "term": "malicious overwrite"},
    )
    assert r.status_code == 403
    assert path.read_bytes() == b"existing-mp3"


def test_lemma_audio_generate_for_concept_forbidden_for_non_editor(
    client: TestClient, test_user
):
    owner, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        attacker = _create_user(
            session, f"bulk_atk_{suffix}", f"bulk_atk_{suffix}@example.com"
        )
        concept_id, _ = _make_lemma(session, owner.id, suffix)
        attacker_headers = {
            "Authorization": f"Bearer {create_access_token(data={'sub': str(attacker.id)})}"
        }

    r = client.post(
        "/api/v1/lemma-audio/generate-for-concept",
        headers=attacker_headers,
        json={"concept_id": concept_id},
    )
    assert r.status_code == 403


def test_flashcard_export_failure_does_not_consume_weekly_quota(
    client: TestClient, test_user
):
    user, headers = test_user

    with Session(engine) as session:
        before = get_weekly_export_count(
            session, user.id, timezone_str=user.timezone
        )

    r = client.post(
        "/api/v1/flashcard-export/pdf",
        headers=headers,
        json={
            "concept_ids": [999999999],
            "languages_front": ["en"],
            "languages_back": ["nl"],
        },
    )
    assert r.status_code == 404

    with Session(engine) as session:
        after = get_weekly_export_count(
            session, user.id, timezone_str=user.timezone
        )
    assert after == before
