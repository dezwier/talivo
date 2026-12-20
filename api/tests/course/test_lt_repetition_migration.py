"""Migration 222: the Lithuanian A1/A2 cards get their repetition, by name."""
import importlib.util
from pathlib import Path

from factories import ensure_lang
from sqlmodel import Session, select

from app.core.database import engine
from app.models.theory_card import TheoryCard

_PATH = Path(__file__).resolve().parents[2] / "alembic" / "versions" / "222_lt_repetition.py"
_spec = importlib.util.spec_from_file_location("migration_222", _PATH)
migration = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(migration)


def test_the_lists_judge_200_cards_once_each():
    names = migration.DRILL + migration.ONCE
    assert len(names) == len(set(names)) == 200
    assert "phonology.consonants.caron_s" in migration.ONCE
    assert "syntax.negation.object_genitive" in migration.DRILL


def _card(session, name, *, learning="lt", cefr="A1", repetition=None, step=1):
    session.add(TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=2, step=step, name=name,
        cefr=cefr, scope="s", example="e", catalog_llm_model="m", repetition=repetition,
    ))


def test_fill_sets_lt_a1_a2_cards_without_one():
    with Session(engine) as session:
        for code in ("en", "lt", "it"):
            ensure_lang(session, code)
        _card(session, "phonology.consonants.caron_s", step=1)
        _card(session, "syntax.negation.object_genitive", step=2)
        _card(session, "morphology.genitive.masculine_as_plural", cefr="A2", step=3)
        _card(session, "syntax.liking.patinka", cefr="A2", repetition="once", step=4)  # judged already
        _card(session, "syntax.unknown.card", step=5)
        _card(session, "phonology.consonants.caron_c", cefr="B1", step=6)
        _card(session, "phonology.consonants.caron_z", learning="it", step=7)
        session.commit()
        assert migration.fill(session.connection()) == 3
        session.commit()
        got = {c.step: c.repetition for c in session.exec(select(TheoryCard)).all()}
        assert got == {1: "once", 2: "drill", 3: "drill", 4: "once", 5: None, 6: None, 7: None}
