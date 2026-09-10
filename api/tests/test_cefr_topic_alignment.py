"""Keep concept.cefr in lockstep with CEFR vocab topic membership."""

from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user_topic import UserTopic
from app.services.admin_concept_service import update_concept_admin
from app.services.concept_service.crud import (
    create_concept_with_topics,
    update_concept_logic,
)
from conftest import _create_user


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
        admin = _create_user(session, "cefr_admin", "cefr_admin@example.com")
        admin.is_admin = True
        session.add(admin)
        session.commit()
        session.refresh(admin)

        a1 = _public_vocab(session, "A1")
        extra = Topic(name="Other deck", visibility=TopicVisibility.PRIVATE)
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
        admin = _create_user(session, "cefr_admin2", "cefr_admin2@example.com")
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
        user = _create_user(session, "cefr_app", "cefr_app@example.com")
        a1 = _public_vocab(session, "A1")
        session.add(
            UserTopic(user_id=user.id, topic_id=a1.id, owner=True)
        )
        session.commit()

        concept = create_concept_with_topics(
            session,
            term="tree",
            user_id=user.id,
            topic_ids=[a1.id],
        )
        assert concept.cefr == "A1"


def test_app_removing_cefr_topic_clears_cefr():
    with Session(engine) as session:
        user = _create_user(session, "cefr_app2", "cefr_app2@example.com")
        a1 = _public_vocab(session, "A1")
        other = Topic(name="My sentences", visibility=TopicVisibility.PRIVATE)
        session.add(other)
        session.flush()
        session.add(UserTopic(user_id=user.id, topic_id=a1.id, owner=True))
        session.add(UserTopic(user_id=user.id, topic_id=other.id, owner=True))
        session.commit()

        concept = create_concept_with_topics(
            session,
            term="forest",
            user_id=user.id,
            topic_ids=[a1.id, other.id],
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


def _private_words_topic(session: Session, name: str) -> Topic:
    topic = Topic(
        name=name,
        visibility=TopicVisibility.PRIVATE,
        word_type=TopicWordType.WORDS,
    )
    session.add(topic)
    session.flush()
    return topic


def test_app_keeps_private_legacy_named_decks_on_create():
    """Private 'Vocab A1 - …' decks are not official CEFR topics; keep both links."""
    with Session(engine) as session:
        user = _create_user(session, "cefr_priv", "cefr_priv@example.com")
        food = _private_words_topic(session, "Vocab A1 - Food")
        travel = _private_words_topic(session, "Vocab A1 - Travel")
        session.add(UserTopic(user_id=user.id, topic_id=food.id, owner=True))
        session.add(UserTopic(user_id=user.id, topic_id=travel.id, owner=True))
        session.commit()

        concept = create_concept_with_topics(
            session,
            term="bread",
            user_id=user.id,
            topic_ids=[food.id, travel.id],
        )
        assert concept.cefr is None
        topic_ids = {
            int(row.topic_id)
            for row in session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
            ).all()
        }
        assert topic_ids == {food.id, travel.id}


def test_app_update_does_not_drop_private_legacy_named_deck():
    with Session(engine) as session:
        user = _create_user(session, "cefr_priv2", "cefr_priv2@example.com")
        food = _private_words_topic(session, "Vocab A1 - Food")
        travel = _private_words_topic(session, "Vocab A1 - Travel")
        session.add(UserTopic(user_id=user.id, topic_id=food.id, owner=True))
        session.add(UserTopic(user_id=user.id, topic_id=travel.id, owner=True))
        session.commit()

        concept = create_concept_with_topics(
            session,
            term="ticket",
            user_id=user.id,
            topic_ids=[food.id],
        )
        updated = update_concept_logic(
            session,
            concept_id=concept.id,
            user_id=user.id,
            topic_ids=[food.id, travel.id],
        )
        assert updated.cefr is None
        topic_ids = {
            int(row.topic_id)
            for row in session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == updated.id)
            ).all()
        }
        assert topic_ids == {food.id, travel.id}


def test_admin_setting_cefr_keeps_private_legacy_named_deck():
    with Session(engine) as session:
        admin = _create_user(session, "cefr_admin3", "cefr_admin3@example.com")
        admin.is_admin = True
        session.add(admin)
        session.commit()
        session.refresh(admin)

        a1 = _public_vocab(session, "A1")
        private = _private_words_topic(session, "Vocab A1 - Staging")
        concept = Concept(user_id=admin.id, term="stage", cefr=None)
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=private.id))
        session.commit()

        update_concept_admin(
            session,
            concept_id=concept.id,
            admin_user_id=admin.id,
            term="stage",
            description=None,
            example_sentence=None,
            cefr="A1",
            word_type="noun",
            attribution=None,
            topic_ids=None,
        )

        session.refresh(concept)
        assert concept.cefr == "A1"
        topic_ids = {
            int(row.topic_id)
            for row in session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
            ).all()
        }
        assert topic_ids == {private.id, a1.id}
