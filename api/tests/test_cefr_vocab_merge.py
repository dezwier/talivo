"""Merge per-POS public Vocab CEFR topics into one topic per band."""

from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.user_topic import UserTopic
from app.services.cefr_progress_service.milestones import count_band_vocab_concepts
from app.services.topic_service.cefr_vocab_merge import merge_cefr_pos_topics
from conftest import _create_user


def _public_words_topic(session: Session, name: str) -> Topic:
    topic = Topic(
        name=name,
        visibility=TopicVisibility.PUBLIC,
        word_type=TopicWordType.WORDS,
    )
    session.add(topic)
    session.flush()
    return topic


def test_merge_cefr_pos_topics_remaps_links_and_subscriptions():
    with Session(engine) as session:
        owner = _create_user(session, "merge_owner", "merge_owner@example.com")
        follower = _create_user(session, "merge_follower", "merge_follower@example.com")

        nouns = _public_words_topic(session, "Vocab A1 - Nouns")
        verbs = _public_words_topic(session, "Vocab A1 - Verbs")
        private = Topic(
            name="Vocab A1 - Nouns",
            visibility=TopicVisibility.PRIVATE,
            word_type=TopicWordType.WORDS,
        )
        session.add(private)
        session.flush()

        cat = Concept(user_id=owner.id, term="cat", word_type="noun", cefr=None)
        run = Concept(user_id=owner.id, term="run", word_type="verb", cefr="B1")
        jump = Concept(user_id=owner.id, term="jump", word_type="verb", cefr="A1")
        orphan = Concept(user_id=owner.id, term="orphan", word_type="noun", cefr="A2")
        session.add_all([cat, run, jump, orphan])
        session.flush()

        session.add(ConceptTopic(concept_id=cat.id, topic_id=nouns.id))
        session.add(ConceptTopic(concept_id=run.id, topic_id=verbs.id))
        session.add(ConceptTopic(concept_id=jump.id, topic_id=nouns.id))
        session.add(ConceptTopic(concept_id=jump.id, topic_id=verbs.id))
        session.add(ConceptTopic(concept_id=cat.id, topic_id=private.id))

        session.add(
            UserTopic(
                user_id=follower.id,
                topic_id=nouns.id,
                subscribed=True,
            )
        )
        session.add(
            UserTopic(
                user_id=follower.id,
                topic_id=verbs.id,
                liked=True,
            )
        )
        session.add(
            UserNotification(
                user_id=follower.id,
                type=UserNotificationType.TOPIC_FOLLOWED,
                topic_id=verbs.id,
                actor_user_id=owner.id,
            )
        )
        session.commit()

        concept_count_before = len(session.exec(select(Concept)).all())
        result = merge_cefr_pos_topics(session)
        session.commit()

        keeper_id = result.keeper_ids["A1"]
        keeper = session.get(Topic, keeper_id)
        assert keeper is not None
        assert keeper.name == "A1 Vocab"
        assert keeper.visibility == TopicVisibility.PUBLIC
        assert keeper.word_type == TopicWordType.WORDS

        leftover_pos = session.exec(
            select(Topic).where(Topic.name.in_(["Vocab A1 - Nouns", "Vocab A1 - Verbs"]))
        ).all()
        assert {topic.id for topic in leftover_pos} == {private.id}

        a1_ids = {
            int(row.concept_id)
            for row in session.exec(
                select(ConceptTopic).where(ConceptTopic.topic_id == keeper_id)
            ).all()
        }
        assert a1_ids == {cat.id, run.id, jump.id}

        private_links = session.exec(
            select(ConceptTopic).where(ConceptTopic.topic_id == private.id)
        ).all()
        assert [link.concept_id for link in private_links] == [cat.id]

        follow = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == follower.id,
                UserTopic.topic_id == keeper_id,
            )
        ).one()
        assert follow.subscribed is True
        assert follow.liked is True

        notes = session.exec(
            select(UserNotification).where(UserNotification.user_id == follower.id)
        ).all()
        assert {note.topic_id for note in notes} == {keeper_id}

        session.refresh(cat)
        session.refresh(run)
        session.refresh(jump)
        session.refresh(orphan)
        assert cat.cefr == "A1"
        assert run.cefr == "A1"
        assert jump.cefr == "A1"
        assert orphan.cefr == "A2"

        a2_topic = session.exec(
            select(Topic).where(Topic.name == "A2 Vocab")
        ).first()
        assert a2_topic is not None
        orphan_topics = {
            int(row.topic_id)
            for row in session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == orphan.id)
            ).all()
        }
        assert orphan_topics == {int(a2_topic.id)}

        assert len(session.exec(select(Concept)).all()) == concept_count_before
        assert count_band_vocab_concepts(session, band="A1") == 3


def test_merge_prefers_existing_canonical_topic():
    with Session(engine) as session:
        user = _create_user(session, "merge_keep", "merge_keep@example.com")
        canonical = _public_words_topic(session, "A1 Vocab")
        nouns = _public_words_topic(session, "Vocab A1 - Nouns")
        concept = Concept(user_id=user.id, term="dog", word_type="noun")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=nouns.id))
        session.commit()

        result = merge_cefr_pos_topics(session)
        session.commit()

        assert result.keeper_ids["A1"] == canonical.id
        assert session.get(Topic, nouns.id) is None
        links = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
        ).all()
        assert [link.topic_id for link in links] == [canonical.id]
