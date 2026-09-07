"""Admin regenerate-article and generate-practice-questions endpoints."""
from __future__ import annotations

import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.grammar_question import GrammarQuestion
from app.models.models import GrammarCatalog, Language, User
from app.services.grammar_catalog_service.article_generate import ARTICLE_MAX_OUTPUT_TOKENS
from app.services.grammar_catalog_service.quiz import replace_quiz_for_catalog


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _mcq(*, qid: str, chapter: int = 1, kind: str = "practice") -> dict:
    return {
        "id": qid,
        "chapter": chapter,
        "type": "mcq",
        "kind": kind,
        "prompt": f"Prompt {qid}",
        "explain": "la is feminine singular.",
        "choices": [
            {"id": "a", "text": "il"},
            {"id": "b", "text": "la"},
            {"id": "c", "text": "i"},
            {"id": "d", "text": "gli"},
        ],
        "correct_id": "b",
    }


def _seed_article(
    session: Session,
    *,
    questions: list[dict] | None = None,
    text: str = "## Forms\n\nLe and la agree with gender.",
) -> int:
    _ensure_lang(session, "it", "Italian")
    _ensure_lang(session, "en", "English (British)")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="it",
        name="syntax.articles.admin",
        description="Feature blurb",
        example="Ciao.",
        cefr="A1",
        step=1,
        model="test-model",
        title="Definite articles",
        article_description="How the article works.",
        text=text,
        quiz_weight="standard" if questions else None,
    )
    session.add(catalog)
    session.commit()
    session.refresh(catalog)
    if questions:
        replace_quiz_for_catalog(
            session,
            catalog,
            {"weight": "standard", "questions": questions},
        )
        session.commit()
    return int(catalog.id)


def _admin_headers(session: Session) -> dict:
    admin = User(
        username=f"article_admin_{uuid.uuid4().hex[:8]}",
        email=f"article_admin_{uuid.uuid4().hex[:8]}@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="it",
        is_admin=True,
    )
    session.add(admin)
    session.commit()
    session.refresh(admin)
    token = create_access_token(data={"sub": str(admin.id)})
    return {"Authorization": f"Bearer {token}"}


def _question_slugs(session: Session, catalog_id: int) -> list[str]:
    rows = session.exec(
        select(GrammarQuestion.slug)
        .where(GrammarQuestion.grammar_catalog_id == catalog_id)
        .order_by(GrammarQuestion.sort_order, GrammarQuestion.id)
    ).all()
    return list(rows)


def _patch_enqueue(monkeypatch, enqueued: list[int]) -> None:
    async def fake_enqueue(_redis, catalog_id: int) -> str:
        enqueued.append(catalog_id)
        return f"grammar-practice-quiz-{catalog_id}"

    monkeypatch.setattr(
        "app.api.v1.endpoints.grammar_catalog.jq.enqueue_grammar_practice_quiz_job",
        fake_enqueue,
    )


def test_regenerate_article_requires_auth(client: TestClient):
    r = client.post("/api/v1/grammar-catalog/1/regenerate-article")
    assert r.status_code in (401, 403)


def test_regenerate_article_requires_admin(client: TestClient, auth_headers: dict):
    r = client.post(
        "/api/v1/grammar-catalog/1/regenerate-article",
        headers=auth_headers,
    )
    assert r.status_code == 403


def test_generate_practice_questions_requires_admin(
    client: TestClient, auth_headers: dict
):
    r = client.post(
        "/api/v1/grammar-catalog/1/generate-practice-questions",
        headers=auth_headers,
    )
    assert r.status_code == 403


def test_regenerate_article_rewrites_body_and_keeps_quiz(
    client: TestClient, monkeypatch
):
    client.get("/health")
    with Session(engine) as session:
        catalog_id = _seed_article(
            session,
            questions=[_mcq(qid="theory-1", kind="theory"), _mcq(qid="p1")],
        )
        headers = _admin_headers(session)

    seen: dict[str, object] = {}

    def _fake(**kwargs):
        seen.update(kwargs)
        return (
            {
                "description": "New short description.",
                "text": "## New forms\n\nRewritten body.",
                "feature_title": "New title",
            },
            {"total_tokens": 3, "cost_usd": 0.0},
        )

    monkeypatch.setattr(
        "app.services.grammar_catalog_service.article_generate.call_gemini_api",
        _fake,
    )
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.article_generate.get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/regenerate-article",
        headers=headers,
    )
    assert r.status_code == 200
    body = r.json()
    assert body["id"] == catalog_id
    assert body["title"] == "New title"
    assert body["description"] == "New short description."
    assert body["text"] == "## New forms\n\nRewritten body."
    quiz_slugs = [q["slug"] for q in (body.get("quiz") or {}).get("questions") or []]
    assert quiz_slugs == ["theory-1", "p1"]
    assert seen["max_output_tokens"] == ARTICLE_MAX_OUTPUT_TOKENS
    assert seen["response_mime_type_json"] is True
    assert "exhaustive for THIS feature" in str(seen.get("prompt") or "")

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.text == "## New forms\n\nRewritten body."
        assert catalog.quiz_weight == "standard"
        assert _question_slugs(session, catalog_id) == ["theory-1", "p1"]


def test_regenerate_article_404_without_body(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        _ensure_lang(session, "it", "Italian")
        _ensure_lang(session, "en", "English (British)")
        catalog = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="syntax.articles.empty",
            description="Feature blurb",
            example="Ciao.",
            cefr="A1",
            step=1,
        )
        session.add(catalog)
        session.commit()
        catalog_id = int(catalog.id)
        headers = _admin_headers(session)

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/regenerate-article",
        headers=headers,
    )
    assert r.status_code == 404


def test_generate_practice_questions_enqueues_top_up(client: TestClient, monkeypatch):
    client.get("/health")
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    with Session(engine) as session:
        catalog_id = _seed_article(session, questions=[_mcq(qid="p1")])
        headers = _admin_headers(session)

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/generate-practice-questions",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"status": "generating", "questions": []}
    assert enqueued == [catalog_id]


def test_generate_practice_questions_exhausted_at_cap(client: TestClient, monkeypatch):
    client.get("/health")
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    monkeypatch.setattr(
        "app.api.v1.endpoints.grammar_catalog.MAX_PRACTICE_QUESTIONS_PER_ARTICLE",
        1,
    )
    with Session(engine) as session:
        catalog_id = _seed_article(session, questions=[_mcq(qid="p1")])
        headers = _admin_headers(session)

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/generate-practice-questions",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"status": "exhausted", "questions": []}
    assert enqueued == []
