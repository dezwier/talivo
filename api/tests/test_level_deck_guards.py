"""Only a public words deck with a level name is a level deck: a user's own words decks are not."""

import pytest
from factories import make_concept, make_topic, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.services.concept_service.cefr_topics import (
    align_concept_cefr_and_topics,
    is_level_deck,
    level_deck_ids,
)
from app.services.concept_service.topic_links import check_words_pack_holds_words


def test_private_deck_named_like_a_level_gives_no_level():
    with Session(engine) as session:
        user = make_user(session)
        deck = make_topic(session, owner=user, name="A1 Vocab", word_type="words")
        concept = make_concept(
            session, user_id=user.id, term="window", kind="words", word_type="noun", topic_ids=[deck.id]
        )
        align_concept_cefr_and_topics(session, concept, cefr_is_authoritative=False)
        session.commit()
        assert concept.cefr is None
        links = session.exec(select(ConceptTopic.topic_id).where(ConceptTopic.concept_id == concept.id)).all()
        assert list(links) == [deck.id]


def test_user_words_deck_accepts_card_without_pos():
    with Session(engine) as session:
        user = make_user(session)
        deck = make_topic(session, owner=user, name="Mine", word_type="words")
        concept = make_concept(session, user_id=user.id, term="window", kind="words", topic_ids=[deck.id])
        check_words_pack_holds_words(session, concept)


def test_level_pack_still_refuses_a_sentence():
    with Session(engine) as session:
        admin = make_user(session, is_admin=True)
        pack = make_topic(session, owner=admin, name="A1.1 Vocab", word_type="words", visibility="public")
        concept = make_concept(session, user_id=admin.id, term="Good morning", topic_ids=[pack.id])
        with pytest.raises(ValueError, match="A1.1 Vocab"):
            check_words_pack_holds_words(session, concept)


@pytest.mark.parametrize(
    "name, word_type, visibility, expected",
    [
        ("A1.3 Vocab", "words", "public", True),
        ("A1.3 Vocab", "words", "private", False),
        ("A1 Vocab", "sentences", "public", False),
        ("Kitchen", "words", "public", False),
    ],
)
def test_is_level_deck(name, word_type, visibility, expected):
    with Session(engine) as session:
        owner = make_user(session)
        deck = make_topic(session, owner=owner, name=name, word_type=word_type, visibility=visibility)
        assert is_level_deck(deck) is expected
        assert level_deck_ids(session, [deck.id]) == ({deck.id} if expected else set())
