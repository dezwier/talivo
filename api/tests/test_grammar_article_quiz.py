"""Validator and grammar_article_quiz cron: write / skip / overwrite."""
from __future__ import annotations

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs import grammar_article_quiz, grammar_articles
from app.models.models import GrammarCatalog, Language
from app.services.grammar_catalog_service.quiz import (
    QuizValidationError,
    validate_quiz_payload,
)


def _mcq(*, qid: str = "it-def-art-c1-01", chapter: int = 1) -> dict:
    return {
        "id": qid,
        "chapter": chapter,
        "type": "mcq",
        "prompt": "Which Italian article is feminine singular?",
        "explain": "la marks feminine singular.",
        "choices": [
            {"id": "a", "text": "il"},
            {"id": "b", "text": "la"},
            {"id": "c", "text": "i"},
            {"id": "d", "text": "gli"},
        ],
        "correct_id": "b",
    }


def _match(*, qid: str = "it-def-art-c1-02", chapter: int = 1) -> dict:
    return {
        "id": qid,
        "chapter": chapter,
        "type": "match",
        "prompt": "Match each article with its use.",
        "explain": "il/lo/la/i each mark a different number or gender.",
        "pairs": [
            {"left": "il", "right": "masculine singular"},
            {"left": "la", "right": "feminine singular"},
            {"left": "i", "right": "masculine plural"},
        ],
    }


def _order(*, qid: str = "it-def-art-c1-03", chapter: int = 1) -> dict:
    return {
        "id": qid,
        "chapter": chapter,
        "type": "order",
        "prompt": "Put the words in Italian order.",
        "explain": "The article comes before the noun.",
        "tokens": ["la", "casa", "grande"],
        "correct": ["la", "casa", "grande"],
    }


def test_validate_quiz_payload_accepts_mcq_match_and_order():
    quiz = validate_quiz_payload(
        {"weight": "heavy", "questions": [_mcq(), _match(), _order()]},
        chapter_count=1,
    )
    assert quiz["version"] == 1
    assert quiz["weight"] == "heavy"
    assert [q["type"] for q in quiz["questions"]] == ["mcq", "match", "order"]


def test_validate_quiz_payload_none_weight_stores_empty_bank():
    quiz = validate_quiz_payload({"weight": "none", "questions": []}, chapter_count=2)
    assert quiz == {"version": 1, "weight": "none", "questions": []}


def test_validate_quiz_payload_rejects_non_none_weight_with_no_valid_questions():
    with pytest.raises(QuizValidationError):
        validate_quiz_payload({"weight": "standard", "questions": []}, chapter_count=1)


def test_validate_quiz_payload_drops_unknown_types_and_duplicate_ids():
    quiz = validate_quiz_payload(
        {
            "weight": "light",
            "questions": [
                _mcq(qid="keep-me"),
                {**_mcq(qid="keep-me"), "prompt": "duplicate id"},
                {
                    "id": "bad-type",
                    "chapter": 1,
                    "type": "cloze",
                    "prompt": "Fill in.",
                    "explain": "nope",
                },
            ],
        },
        chapter_count=1,
    )
    assert [q["id"] for q in quiz["questions"]] == ["keep-me"]


def test_validate_quiz_payload_drops_chapter_out_of_range():
    quiz = validate_quiz_payload(
        {
            "weight": "light",
            "questions": [_mcq(qid="ok", chapter=1), _mcq(qid="too-far", chapter=9)],
        },
        chapter_count=1,
    )
    assert [q["id"] for q in quiz["questions"]] == ["ok"]


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _seed_article_row(session: Session, *, quiz: dict | None = None) -> int:
    _ensure_lang(session, "it", "Italian")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="it",
        name="syntax.articles.quiz",
        description="Feature blurb",
        example="Ciao.",
        cefr="A1",
        step=1,
        title="Definite articles",
        article_description="How the article works.",
        text="## Forms\n\nLe and la agree with gender.",
        quiz=quiz,
    )
    session.add(catalog)
    session.commit()
    return int(catalog.id)


def _valid_llm_quiz() -> dict:
    return {"weight": "standard", "questions": [_mcq()]}


def test_quiz_job_writes_quiz_skips_when_present_and_overwrite_replaces(
    client, monkeypatch, capsys
):
    client.get("/health")
    with Session(engine) as session:
        catalog_id = _seed_article_row(session)

    monkeypatch.setattr(
        grammar_article_quiz,
        "call_gemini_api",
        lambda **_kwargs: (
            _valid_llm_quiz(),
            {"total_tokens": 4, "cost_usd": 0.0},
        ),
    )
    monkeypatch.setattr(
        grammar_article_quiz,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    out = capsys.readouterr().out
    assert "Candidates: 1 missing quizzes; will generate 1" in out
    assert "OK [1/1] en-it A1 step=1 syntax.articles.quiz" in out

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.quiz is not None
        assert catalog.quiz["weight"] == "standard"
        assert catalog.quiz["questions"][0]["id"] == "it-def-art-c1-01"

    calls = {"n": 0}

    def _should_not_call(**_kwargs):
        calls["n"] += 1
        raise AssertionError("Gemini should not run when quiz is already present")

    monkeypatch.setattr(grammar_article_quiz, "call_gemini_api", _should_not_call)

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )
    skip_out = capsys.readouterr().out
    assert "Candidates: 0 missing quizzes" in skip_out
    assert calls["n"] == 0

    replacement = {
        "weight": "light",
        "questions": [_mcq(qid="replaced-01")],
    }
    monkeypatch.setattr(
        grammar_article_quiz,
        "call_gemini_api",
        lambda **_kwargs: (replacement, {"total_tokens": 2, "cost_usd": 0.0}),
    )

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=True,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.quiz["questions"][0]["id"] == "replaced-01"


def test_grammar_articles_overwrite_clears_quiz(client, monkeypatch, capsys):
    client.get("/health")
    existing = {"version": 1, "weight": "standard", "questions": [_mcq()]}
    with Session(engine) as session:
        catalog_id = _seed_article_row(session, quiz=existing)

    monkeypatch.setattr(
        grammar_articles,
        "call_gemini_api",
        lambda **_kwargs: (
            {
                "description": "Short EN",
                "text": "New article body",
                "feature_title": "New title",
            },
            {"total_tokens": 3, "cost_usd": 0.0},
        ),
    )
    monkeypatch.setattr(
        grammar_articles,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_articles.run(
            session,
            overwrite=True,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.text == "New article body"
        assert catalog.quiz is None
