"""Oneshot grammar_question.kind classifier."""
from __future__ import annotations

from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_question_kind_backfill as kind_backfill
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_question import GrammarQuestion
from app.models.language import Language


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _seed_untagged_questions(session: Session) -> list[int]:
    _ensure_lang(session, "en", "English")
    _ensure_lang(session, "it", "Italian")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="it",
        name="syntax.kind.backfill",
        description="d",
        example="e",
        cefr="A1",
        step=1,
        title="T",
        article_description="D",
        text="## Forms\n\nLa.",
        quiz_weight="standard",
    )
    session.add(catalog)
    session.commit()
    catalog_id = int(catalog.id)
    rows = [
        GrammarQuestion(
            grammar_catalog_id=catalog_id,
            slug="q-theory",
            sort_order=0,
            chapter=1,
            type="mcq",
            kind=None,
            prompt="Which Italian article is feminine singular?",
            explain="la marks feminine singular.",
            payload={
                "choices": [
                    {"id": "a", "text": "il"},
                    {"id": "b", "text": "la"},
                    {"id": "c", "text": "i"},
                    {"id": "d", "text": "gli"},
                ],
                "correct_id": "b",
            },
        ),
        GrammarQuestion(
            grammar_catalog_id=catalog_id,
            slug="q-practice",
            sort_order=1,
            chapter=1,
            type="order",
            kind=None,
            prompt="Put the words in Italian order.",
            explain="The article comes before the noun.",
            payload={
                "tokens": ["la", "casa", "grande"],
                "correct": ["la", "casa", "grande"],
            },
        ),
    ]
    session.add_all(rows)
    session.commit()
    return [int(row.id) for row in rows]


def test_parse_classifications_keeps_valid_ids_and_kinds():
    parsed = kind_backfill.parse_classifications(
        {
            "items": [
                {"id": 1, "kind": "theory"},
                {"id": "2", "kind": "PRACTICE"},
                {"id": 3, "kind": "cloze"},
                {"id": 99, "kind": "theory"},
                {"id": 1, "kind": "practice"},
            ]
        },
        allowed_ids={1, 2, 3},
    )
    assert parsed == {1: "theory", 2: "practice"}


def test_parse_classifications_accepts_bare_list_and_aliases():
    parsed = kind_backfill.parse_classifications(
        [{"id": 1, "kind": "t"}, {"id": 2, "kind": "p"}],
        allowed_ids={1, 2},
    )
    assert parsed == {1: "theory", 2: "practice"}


def test_kind_backfill_writes_kinds_and_is_idempotent(client, monkeypatch):
    client.get("/health")
    with Session(engine) as session:
        ids = _seed_untagged_questions(session)

    seen: dict = {}

    def _fake(**kwargs):
        seen.update(kwargs)
        return (
            {
                "items": [
                    {"id": ids[0], "kind": "theory"},
                    {"id": ids[1], "kind": "practice"},
                ]
            },
            {"total_tokens": 1, "cost_usd": 0.0},
        )

    monkeypatch.setattr(kind_backfill, "call_gemini_api", _fake)
    monkeypatch.setattr(kind_backfill, "get_gemini_model", lambda: "test-model")

    with Session(engine) as session:
        stats = kind_backfill.run(session)
    assert stats["classified"] == 2
    assert stats["failed_batches"] == 0
    assert seen["thinking_level"] == "low"
    assert seen["max_output_tokens"] == 8192

    with Session(engine) as session:
        rows = session.exec(
            select(GrammarQuestion).where(GrammarQuestion.id.in_(ids))
        ).all()
        by_id = {int(row.id): row.kind for row in rows}
        assert by_id[ids[0]] == "theory"
        assert by_id[ids[1]] == "practice"

        stats2 = kind_backfill.run(session)
    assert stats2["candidates"] == 0


def test_classify_prompt_asks_for_compact_json():
    prompt = kind_backfill.build_classify_prompt(
        [{"id": 1, "type": "mcq", "prompt": "Which form?"}]
    )
    assert "no extra whitespace" in prompt
    assert '{"items":[{"id":123,"kind":"theory"}' in prompt


def test_kind_backfill_dry_run_does_not_write(client, monkeypatch):
    client.get("/health")
    with Session(engine) as session:
        ids = _seed_untagged_questions(session)

    def _fake(**_kwargs):
        return (
            {"items": [{"id": ids[0], "kind": "theory"}]},
            {"total_tokens": 1, "cost_usd": 0.0},
        )

    monkeypatch.setattr(kind_backfill, "call_gemini_api", _fake)
    monkeypatch.setattr(kind_backfill, "get_gemini_model", lambda: "test-model")

    with Session(engine) as session:
        stats = kind_backfill.run(session, dry_run=True)
    assert stats["classified"] == 1

    with Session(engine) as session:
        row = session.get(GrammarQuestion, ids[0])
        assert row is not None
        assert row.kind is None
