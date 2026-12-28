"""Keep concept.cefr in lockstep with CEFR vocab topic membership."""

import pytest
from factories import make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import CardKind, TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user_topic import UserTopic
from app.services.admin_concept_service import update_concept_admin
from app.services.concept_service.crud import (
    create_concept_with_topics,
    update_concept_logic,
)


def _public_vocab(session: Session, band: str) -> Topic:
    topic = Topic(
        name=f"{band} Vocab",
        visibility=TopicVisibility.PUBLIC,
        word_type=TopicWordType.WORDS,
    )
    session.add(topic)
    session.flush()
    return topic


def test_admin_setting_cefr_attaches_matching_vocab_topic():
    with Session(engine) as session:
        admin = make_user(session, username="cefr_admin", email="cefr_admin@example.com")
        admin.is_admin = True
        session.add(admin)
        session.commit()
        session.refresh(admin)

        a1 = _public_vocab(session, "A1")
        extra = Topic(name="Other deck", visibility=TopicVisibility.PRIVATE, word_type=TopicWordType.WORDS)
        session.add(extra)
        session.flush()
        concept = Concept(user_id=admin.id, term="hello", cefr=None)
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=extra.id))
        session.commit()

        update_concept_admin(
            session,
            concept_id=concept.id,
            admin_user_id=admin.id,
            term="hello",
            description=None,
            example_sentence=None,
            cefr="A1",
            word_type="noun",
            attribution=None,
            topic_ids=[extra.id],
        )

        session.refresh(concept)
        assert concept.cefr == "A1"
        topic_ids = {
            int(row.topic_id)
            for row in session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
            ).all()
        }
        assert topic_ids == {extra.id, a1.id}


def test_admin_clearing_cefr_unlinks_vocab_topic():
    with Session(engine) as session:
        admin = make_user(session, username="cefr_admin2", email="cefr_admin2@example.com")
        admin.is_admin = True
        session.add(admin)
        session.commit()
        session.refresh(admin)

        a1 = _public_vocab(session, "A1")
        concept = Concept(user_id=admin.id, term="bye", cefr="A1")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=a1.id))
        session.commit()

        update_concept_admin(
            session,
            concept_id=concept.id,
            admin_user_id=admin.id,
            term="bye",
            description=None,
            example_sentence=None,
            cefr=None,
            word_type=None,
            attribution=None,
            topic_ids=None,
        )

        session.refresh(concept)
        assert concept.cefr is None
        links = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
        ).all()
        assert links == []


def test_app_assigning_cefr_topic_sets_cefr():
    with Session(engine) as session:
        user = make_user(session, username="cefr_app", email="cefr_app@example.com")
        a1 = _public_vocab(session, "A1")
        session.add(
            UserTopic(user_id=user.id, topic_id=a1.id, owner=True)
        )
        session.commit()

        # The app makes cards without a word type: sentences. A words pack takes words only.
        with pytest.raises(ValueError, match="cannot be in the words pack A1 Vocab"):
            create_concept_with_topics(session, term="tree", user_id=user.id, topic_ids=[a1.id])
        assert session.exec(select(Concept).where(Concept.term == "tree")).first() is None

        concept = create_concept_with_topics(session, term="tree", user_id=user.id, topic_ids=[], kind=CardKind.WORDS)
        concept.word_type = "noun"
        session.add(concept)
        session.commit()
        updated = update_concept_logic(session, concept_id=concept.id, user_id=user.id, topic_ids=[a1.id])
        assert updated.cefr == "A1"


def test_app_removing_cefr_topic_clears_cefr():
    with Session(engine) as session:
        user = make_user(session, username="cefr_app2", email="cefr_app2@example.com")
        a1 = _public_vocab(session, "A1")
        other = Topic(name="My words", visibility=TopicVisibility.PRIVATE, word_type=TopicWordType.WORDS)
        session.add(other)
        session.flush()
        session.add(UserTopic(user_id=user.id, topic_id=a1.id, owner=True))
        session.add(UserTopic(user_id=user.id, topic_id=other.id, owner=True))
        session.commit()

        concept = create_concept_with_topics(session, term="forest", user_id=user.id, topic_ids=[other.id])
        concept.word_type = "noun"
        session.add(concept)
        session.commit()
        concept = update_concept_logic(
            session, concept_id=concept.id, user_id=user.id, topic_ids=[a1.id, other.id],
        )
        assert concept.cefr == "A1"

        updated = update_concept_logic(
            session,
            concept_id=concept.id,
            user_id=user.id,
            topic_ids=[other.id],
        )
        assert updated.cefr is None
        topic_ids = {
            int(row.topic_id)
            for row in session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == updated.id)
            ).all()
        }
        assert topic_ids == {other.id}


def test_a_sentence_takes_no_cefr_level():
    """A level is for words: a card of a sentences pack keeps none and joins no vocab pack,
    also when an admin sends one."""
    with Session(engine) as session:
        admin = make_user(session, username="sentence_admin", email="sentence_admin@example.com")
        admin.is_admin = True
        a1 = _public_vocab(session, "A1")
        phrases = Topic(name="Phrases", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.SENTENCES)
        concept = Concept(user_id=admin.id, term="Good morning", cefr="A1")
        session.add_all([admin, phrases, concept])
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=phrases.id, position=1))
        session.commit()

        def edit(topic_ids):
            update_concept_admin(
                session, concept_id=concept.id, admin_user_id=admin.id, term="Good morning", description=None,
                example_sentence=None, cefr="A1", word_type=None, attribution=None, topic_ids=topic_ids,
            )
            session.commit()
            session.refresh(concept)
            return {link.topic_id for link in session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept.id))}

        assert edit(None) == {phrases.id} and concept.cefr is None
        # A words pack holds words only: a sentence (no word type) is refused there.
        with pytest.raises(ValueError, match="cannot be in the words pack A1 Vocab"):
            edit([phrases.id, a1.id])
        session.refresh(concept)
        assert concept.cefr is None
        links = session.exec(select(ConceptTopic.topic_id).where(ConceptTopic.concept_id == concept.id)).all()
        assert set(links) == {phrases.id}
