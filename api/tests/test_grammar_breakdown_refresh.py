"""Refresh must not discard a shared grammar breakdown for other learners."""

import json
import uuid
from datetime import datetime

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import (
    Concept,
    ConceptCreationLog,
    GrammarBreakdown,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    Script,
    User,
    UserAuthIdentity,
)


def _headers_for(user: User) -> dict[str, str]:
    token = create_access_token(data={"sub": str(user.id)})
    return {"Authorization": f"Bearer {token}"}


def _create_user(session: Session, suffix: str) -> User:
    user = User(
        username=f"gb_refresh_{suffix}",
        email=f"gb_refresh_{suffix}@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="es",
    )
    session.add(user)
    session.commit()
    session.refresh(user)
    session.add(
        UserAuthIdentity(
            user_id=user.id,
            provider="password",
            provider_user_id=str(user.id),
        )
    )
    session.commit()
    session.refresh(user)
    return user


def _ensure_es_default_script(session: Session) -> int:
    if session.get(Language, "es") is None:
        session.add(Language(code="es", name="Spanish (Spain)"))
        session.flush()
    latin = session.exec(select(Script).where(Script.code == "latin")).first()
    if latin is None:
        latin = Script(code="latin", name="Latin", type="alphabet")
        session.add(latin)
        session.flush()
    if session.get(LanguageScript, ("es", latin.id)) is None:
        session.add(
            LanguageScript(
                language_code="es",
                script_id=latin.id,
                is_default=True,
                learning_order=1,
            )
        )
        session.flush()
    return int(latin.id)


def _seed_breakdown(session: Session, owner: User) -> tuple[int, str]:
    script_id = _ensure_es_default_script(session)
    concept = Concept(user_id=owner.id, term=f"house-{uuid.uuid4().hex[:8]}")
    session.add(concept)
    session.flush()
    lemma = Lemma(
        concept_id=concept.id,
        language_code="es",
        status="active",
        source="test",
    )
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text="casa"))
    original = json.dumps(
        [{"word_group": "casa", "explanation": "old explanation"}],
        ensure_ascii=False,
    )
    session.add(
        GrammarBreakdown(
            lemma_id=lemma.id,
            explanation_language_code="en",
            explanation=original,
        )
    )
    session.commit()
    return int(lemma.id), original


def _stored_explanation(lemma_id: int) -> str | None:
    with Session(engine) as session:
        row = session.exec(
            select(GrammarBreakdown).where(
                GrammarBreakdown.lemma_id == lemma_id,
                GrammarBreakdown.explanation_language_code == "en",
            )
        ).first()
        return None if row is None else row.explanation


def test_refresh_requires_edit_access_and_keeps_breakdown(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"owner_{suffix}")
        stranger = _create_user(session, f"stranger_{suffix}")
        lemma_id, original = _seed_breakdown(session, owner)
        stranger_headers = _headers_for(stranger)

    denied = client.get(
        f"/api/v1/grammar-breakdown/{lemma_id}",
        params={"refresh": "true", "explanation_language": "en"},
        headers=stranger_headers,
    )
    assert denied.status_code == 403
    assert _stored_explanation(lemma_id) == original

    # A cache read, including refresh combined with only_from_db, does not delete.
    cached = client.get(
        f"/api/v1/grammar-breakdown/{lemma_id}",
        params={
            "refresh": "true",
            "only_from_db": "true",
            "explanation_language": "en",
        },
        headers=stranger_headers,
    )
    assert cached.status_code == 200
    assert cached.json()["breakdown"][0]["explanation"] == "old explanation"
    assert _stored_explanation(lemma_id) == original


def test_refresh_generation_failure_keeps_breakdown(
    client: TestClient, monkeypatch
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"fail_{suffix}")
        lemma_id, original = _seed_breakdown(session, owner)
        headers = _headers_for(owner)

    def _boom(*_args, **_kwargs):
        raise ValueError("LLM did not return a list")

    monkeypatch.setattr(
        "app.services.grammar_breakdown_service.service.call_gemini_api",
        _boom,
    )

    response = client.get(
        f"/api/v1/grammar-breakdown/{lemma_id}",
        params={"refresh": "true", "explanation_language": "en"},
        headers=headers,
    )
    assert response.status_code == 400
    assert _stored_explanation(lemma_id) == original


def test_refresh_over_quota_keeps_breakdown(client: TestClient, monkeypatch):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"quota_{suffix}")
        lemma_id, original = _seed_breakdown(session, owner)
        now = datetime.utcnow()
        for _ in range(5):
            session.add(ConceptCreationLog(user_id=owner.id, created_at=now))
        session.commit()
        headers = _headers_for(owner)

    def _should_not_call(*_args, **_kwargs):
        raise AssertionError("generation must not start when the daily quota is spent")

    monkeypatch.setattr(
        "app.services.grammar_breakdown_service.service.call_gemini_api",
        _should_not_call,
    )

    response = client.get(
        f"/api/v1/grammar-breakdown/{lemma_id}",
        params={"refresh": "true", "explanation_language": "en"},
        headers=headers,
    )
    assert response.status_code == 403
    assert _stored_explanation(lemma_id) == original


def test_refresh_replaces_breakdown_after_generation_succeeds(
    client: TestClient, monkeypatch
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"ok_{suffix}")
        lemma_id, original = _seed_breakdown(session, owner)
        headers = _headers_for(owner)

    def _fake(*_args, **_kwargs):
        return (
            [{"word_group": "casa", "explanation": "a house"}],
            {"total_tokens": 1},
        )

    monkeypatch.setattr(
        "app.services.grammar_breakdown_service.service.call_gemini_api",
        _fake,
    )

    response = client.get(
        f"/api/v1/grammar-breakdown/{lemma_id}",
        params={"refresh": "true", "explanation_language": "en"},
        headers=headers,
    )
    assert response.status_code == 200
    assert response.json()["breakdown"][0]["explanation"] == "a house"
    stored = _stored_explanation(lemma_id)
    assert stored is not None
    assert "a house" in stored
    assert stored != original
