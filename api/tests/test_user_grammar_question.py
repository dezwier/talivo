"""user_grammar_question: append-only quiz attempt events."""
from __future__ import annotations

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.grammar_question import GrammarQuestion
from app.models.models import GrammarCatalog, Language, UserGrammarQuestion
from app.services.grammar_catalog_service.quiz import replace_quiz_for_catalog


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.exec(select(Language).where(Language.code == code)).first() is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _seed_article_with_question(session: Session) -> tuple[int, int]:
    _ensure_lang(session, "en", "English (British)")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="en",
        name="g.quiz.feature",
        description="d",
        example="e",
        cefr="A1",
        step=1,
        title="T",
        article_description="D",
        text="body",
    )
    session.add(catalog)
    session.commit()
    session.refresh(catalog)
    replace_quiz_for_catalog(
        session,
        catalog,
        {
            "weight": "light",
            "questions": [
                {
                    "id": "mcq-1",
                    "chapter": 1,
                    "type": "mcq",
                    "prompt": "Which form is feminine?",
                    "explain": "la is feminine singular.",
                    "choices": [
                        {"id": "a", "text": "il"},
                        {"id": "b", "text": "la"},
                        {"id": "c", "text": "i"},
                        {"id": "d", "text": "gli"},
                    ],
                    "correct_id": "b",
                }
            ],
        },
    )
    session.commit()
    question = session.exec(
        select(GrammarQuestion).where(
            GrammarQuestion.grammar_catalog_id == int(catalog.id)
        )
    ).first()
    assert question is not None and question.id is not None
    return int(catalog.id), int(question.id)


def test_question_answer_requires_auth(client: TestClient):
    r = client.post(
        "/api/v1/grammar-catalog/questions/1/answers",
        json={"succeeded": True},
    )
    assert r.status_code in (401, 403)


def test_question_answer_404(client: TestClient, auth_headers: dict):
    r = client.post(
        "/api/v1/grammar-catalog/questions/999999/answers",
        headers=auth_headers,
        json={"succeeded": False},
    )
    assert r.status_code == 404


def test_question_answer_appends_events(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        _catalog_id, question_id = _seed_article_with_question(session)

    r1 = client.post(
        f"/api/v1/grammar-catalog/questions/{question_id}/answers",
        headers=headers,
        json={"succeeded": False},
    )
    assert r1.status_code == 200
    first = r1.json()
    assert first["grammar_question_id"] == question_id
    assert first["succeeded"] is False
    assert "answered_at" in first

    r2 = client.post(
        f"/api/v1/grammar-catalog/questions/{question_id}/answers",
        headers=headers,
        json={"succeeded": True},
    )
    assert r2.status_code == 200
    second = r2.json()
    assert second["id"] != first["id"]
    assert second["succeeded"] is True

    with Session(engine) as session:
        rows = session.exec(
            select(UserGrammarQuestion)
            .where(UserGrammarQuestion.user_id == user.id)
            .where(UserGrammarQuestion.grammar_question_id == question_id)
            .order_by(UserGrammarQuestion.id)
        ).all()
    assert len(rows) == 2
    assert [row.succeeded for row in rows] == [False, True]
