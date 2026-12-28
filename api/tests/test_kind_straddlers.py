"""The report of cards that sit in both a sentences deck and a words deck."""

import importlib.util
from pathlib import Path

from sqlalchemy import text
from sqlmodel import Session

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicWordType
from app.models.topic import Topic

_PATH = Path(__file__).resolve().parents[1] / "scripts" / "report_kind_straddlers.py"
_spec = importlib.util.spec_from_file_location("report_kind_straddlers", _PATH)
report = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(report)


def _deck(session: Session, name: str, word_type: TopicWordType, *concepts: Concept) -> Topic:
    topic = Topic(name=name, word_type=word_type)
    session.add(topic)
    session.flush()
    session.add_all(ConceptTopic(concept_id=concept.id, topic_id=topic.id) for concept in concepts)
    session.flush()
    return topic


def _concept(session: Session, term: str) -> Concept:
    concept = Concept(term=term)
    session.add(concept)
    session.flush()
    return concept


def test_straddlers_lists_sentence_decks_holding_cards_of_a_words_deck():
    with Session(engine) as session:
        shared = _concept(session, "shared")
        only_mine = _concept(session, "only mine")
        _deck(session, "Words", TopicWordType.WORDS, shared)
        mine = _deck(session, "Mine", TopicWordType.SENTENCES, shared, only_mine)

        assert report.straddlers(session.connection()) == [(mine.id, "Mine", 1)]


def test_straddlers_is_empty_when_no_card_is_in_both_kinds():
    with Session(engine) as session:
        _deck(session, "Words", TopicWordType.WORDS, _concept(session, "word"))
        _deck(session, "Mine", TopicWordType.SENTENCES, _concept(session, "sentence"))

        assert report.straddlers(session.connection()) == []


def test_straddlers_counts_a_deck_without_a_kind_as_a_sentences_deck():
    with Session(engine) as session:
        shared = _concept(session, "shared")
        _deck(session, "Words", TopicWordType.WORDS, shared)
        legacy = _deck(session, "Legacy", TopicWordType.SENTENCES, shared)
        session.connection().execute(text("UPDATE topic SET word_type = NULL WHERE id = :id"), {"id": legacy.id})

        assert report.straddlers(session.connection()) == [(legacy.id, "Legacy", 1)]
