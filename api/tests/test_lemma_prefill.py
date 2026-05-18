"""Tests for lemma_prefill candidate selection."""
import uuid

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs.lemma_prefill import _candidate_rows, _resolve_topic_filter
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.topic import Topic
from conftest import _create_user


def test_candidate_rows_topic_filter_limits_to_selected_topics():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(
            session,
            username=f"lemma_prefill_{suffix}",
            email=f"lemma_prefill_{suffix}@example.com",
        )
        user.lang_learning = "en"
        user.lang_native = "nl"
        session.add(user)

        topic_a = Topic(name=f"Topic A {suffix}", visibility=TopicVisibility.PUBLIC)
        topic_b = Topic(name=f"Topic B {suffix}", visibility=TopicVisibility.PUBLIC)
        session.add(topic_a)
        session.add(topic_b)
        session.flush()

        concept_a = Concept(user_id=user.id, term=f"alpha-{suffix}")
        concept_b = Concept(user_id=user.id, term=f"beta-{suffix}")
        session.add(concept_a)
        session.add(concept_b)
        session.flush()

        session.add(ConceptTopic(concept_id=concept_a.id, topic_id=topic_a.id))
        session.add(ConceptTopic(concept_id=concept_b.id, topic_id=topic_b.id))
        session.commit()

        topic_a_id = topic_a.id
        concept_a_id = concept_a.id
        concept_b_id = concept_b.id

    with Session(engine) as session:
        filtered = _candidate_rows(
            session,
            language_filter={"en"},
            topic_filter={topic_a_id},
        )
        unfiltered = _candidate_rows(
            session,
            language_filter={"en"},
            topic_filter=None,
        )

    filtered_ids = {concept_id for concept_id, _lang, *_rest in filtered}
    unfiltered_ids = {concept_id for concept_id, _lang, *_rest in unfiltered}

    assert concept_a_id in filtered_ids
    assert concept_b_id not in filtered_ids
    assert concept_a_id in unfiltered_ids
    assert concept_b_id in unfiltered_ids


def test_resolve_topic_filter_accepts_id_and_name():
    suffix = uuid.uuid4().hex[:8]
    topic_name = f"Vocab Deck {suffix}"
    with Session(engine) as session:
        topic = Topic(name=topic_name, visibility=TopicVisibility.PUBLIC)
        session.add(topic)
        session.commit()
        session.refresh(topic)
        topic_id = topic.id

    with Session(engine) as session:
        by_id = _resolve_topic_filter(session, [str(topic_id)])
        by_name = _resolve_topic_filter(session, [topic_name])
        mixed = _resolve_topic_filter(session, [topic_id, topic_name])

    assert by_id == {topic_id}
    assert by_name == {topic_id}
    assert mixed == {topic_id}


def test_resolve_topic_filter_unknown_name_raises():
    with Session(engine) as session:
        with pytest.raises(ValueError, match="unknown topic name"):
            _resolve_topic_filter(session, [f"Missing Topic {uuid.uuid4().hex}"])
