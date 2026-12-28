"""Migration 248: every card gets a kind from the decks it is in, or from its format when it is in none."""

import importlib.util
from pathlib import Path
from typing import Optional

import pytest
from factories import make_concept, make_topic, make_user
from sqlalchemy import text
from sqlmodel import Session

from app.core.database import engine
from app.models.concept import Concept

_PATH = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "248_concept_kind.py"


def _migration():
    spec = importlib.util.spec_from_file_location("migration_248", _PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _backfilled(session: Session, concept: Concept) -> str:
    _migration().backfill_kinds(session.connection())
    session.refresh(concept)
    return concept.kind


def _card(session: Session, *decks: str, pos: Optional[str] = None) -> Concept:
    """A card with this part of speech in one deck of each of these kinds."""
    user = make_user(session)
    topic_ids = [make_topic(session, owner=user, name=f"My {kind}", word_type=kind).id for kind in decks]
    return make_concept(session, user_id=user.id, term="term", word_type=pos, topic_ids=topic_ids)


def test_card_in_words_deck_becomes_word():
    with Session(engine) as session:
        assert _backfilled(session, _card(session, "words")) == "words"


def test_card_in_sentences_deck_stays_sentence_even_with_pos():
    with Session(engine) as session:
        assert _backfilled(session, _card(session, "sentences", pos="noun")) == "sentences"


@pytest.mark.parametrize("pos, kind", [("verb", "words"), (None, "sentences"), (" ", "sentences")])
def test_card_in_no_deck_follows_format(pos, kind):
    with Session(engine) as session:
        assert _backfilled(session, _card(session, pos=pos)) == kind


def test_card_in_deck_without_a_kind_stays_sentence():
    with Session(engine) as session:
        concept = _card(session, "sentences", pos="noun")
        session.connection().execute(text("UPDATE topic SET word_type = NULL"))
        assert _backfilled(session, concept) == "sentences"


def test_backfill_counts_the_cards_it_makes_words():
    with Session(engine) as session:
        _card(session, "words")
        _card(session, pos="verb")
        _card(session, "sentences")
        assert _migration().backfill_kinds(session.connection()) == 2


@pytest.mark.parametrize("other_kind", ["sentences", None])
def test_migration_refuses_straddlers(other_kind):
    with Session(engine) as session:
        concept = _card(session, "words", "sentences")
        if other_kind is None:
            session.connection().execute(text("UPDATE topic SET word_type = NULL WHERE word_type = 'sentences'"))
        with pytest.raises(RuntimeError, match="My sentences"):
            _migration().backfill_kinds(session.connection())
        session.refresh(concept)
        assert concept.kind == "sentences"  # nothing was changed
