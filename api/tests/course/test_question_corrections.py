"""Migration 251: the English-Lithuanian questions that leaned on their card are reworded."""
from factories import ensure_lang
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import TheoryCard, TheoryQuestion
from app.services.course_service.limits import PRINT_PROMPT_MAX
from app.services.course_service.question_corrections import apply_corrections
from app.services.course_service.question_parse import points_at_card
from app.services.pack_order_load import read_csv

ROWS = read_csv("theory_question_corrections/en_lt.csv")
_ROW = next(r for r in ROWS if r["card"] == "morphology.present_o.second_singular")
_CHOICES = {"choices": [{"id": c, "text": t} for c, t in zip("abcd", ("-o", "-au", "-ai", "-ome"))], "correct_id": "c"}


def test_every_new_prompt_stands_alone_and_fits_the_printed_card():
    keys = [(r["generation"], r["card"], r["slug"]) for r in ROWS]
    assert len(keys) == len(set(keys)) == 30
    for row in ROWS:
        assert row["prompt"] != row["old_prompt"]
        assert not points_at_card(row["prompt"]), row["prompt"]
        assert len(row["prompt"]) <= PRINT_PROMPT_MAX, row["prompt"]
        assert len(row["explain"]) <= 120, row["explain"]


def _question(session, *, learning="lt", prompt=None, retired=False, step=1):
    card = TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=int(_ROW["generation"]), step=step,
        name=_ROW["card"], cefr="A1", scope="s", example="e", catalog_llm_model="m",
    )
    session.add(card)
    session.flush()
    question = TheoryQuestion(
        theory_card_id=card.id, slug=_ROW["slug"], type="mcq", kind="theory", prompt=prompt or _ROW["old_prompt"],
        explain="old", payload=_CHOICES, printable=True, llm_model="m",
        retired_at=card.time_inserted if retired else None,
    )
    session.add(question)
    session.flush()
    return question.id


def test_only_the_live_question_with_the_old_prompt_is_reworded():
    with Session(engine) as session:
        for code in ("en", "lt", "it"):
            ensure_lang(session, code)
        live = _question(session)
        other_pair = _question(session, learning="it", step=2)
        session.commit()
        changed, notes = apply_corrections(session.connection(), "en", "lt", [_ROW])
        session.commit()
        assert (changed, notes) == (1, [])
        got = {q.id: q for q in session.exec(select(TheoryQuestion)).all()}
        assert got[live].prompt == _ROW["prompt"]
        assert got[live].explain == _ROW["explain"]
        assert got[live].printable is True
        assert got[other_pair].prompt == _ROW["old_prompt"]
        assert apply_corrections(session.connection(), "en", "lt", [_ROW]) == (0, [])  # a second run changes nothing


def test_a_rewritten_or_retired_question_is_left_and_noted():
    with Session(engine) as session:
        for code in ("en", "lt"):
            ensure_lang(session, code)
        remade = _question(session, prompt="A newer prompt")
        session.commit()
        changed, notes = apply_corrections(session.connection(), "en", "lt", [_ROW])
        assert changed == 0 and "another prompt now" in notes[0]
        session.get(TheoryQuestion, remade).retired_at = session.get(TheoryQuestion, remade).time_inserted
        session.commit()
        changed, notes = apply_corrections(session.connection(), "en", "lt", [_ROW])
        assert changed == 0 and "no live question" in notes[0]
