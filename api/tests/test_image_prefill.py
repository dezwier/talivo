"""Tests for image_prefill candidate selection and quota abort."""
import uuid
from unittest.mock import patch

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs.image_prefill import (
    GeminiQuotaExceededError,
    _candidate_rows,
    _is_gemini_quota_error,
    run,
)
from app.crons.topic_filter import resolve_topic_filter
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.topic import Topic
from conftest import _create_user


def test_is_gemini_quota_error_detects_quota_messages():
    assert _is_gemini_quota_error(
        "Gemini API error: You exceeded your current quota, please check your plan"
    )
    assert _is_gemini_quota_error("Quota exceeded for metric: predict_requests_per_model_per_day")
    assert not _is_gemini_quota_error("Connection timeout")
    assert not _is_gemini_quota_error("file missing at /data/assets/123.jpg")


def test_run_aborts_on_gemini_quota_error():
    quota_msg = (
        "Failed to generate image: Gemini API error: You exceeded your current quota"
    )

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(42, "apple", 1)],
    ), patch(
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=Exception(quota_msg),
    ):
        with Session(engine) as session:
            with pytest.raises(GeminiQuotaExceededError, match="exceeded your current quota"):
                run(
                    session,
                    max_items=10,
                    topics_only=None,
                    priority_topics=None,
                    dry_run=False,
                )


def test_candidate_rows_topics_only_limits_to_selected_topics():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(
            session,
            username=f"image_prefill_{suffix}",
            email=f"image_prefill_{suffix}@example.com",
        )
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
            topics_only={topic_a_id},
            priority_topics={topic_a_id},
        )
        all_rows = _candidate_rows(
            session,
            topics_only=None,
            priority_topics=None,
        )

    filtered_ids = {concept_id for concept_id, _term, _users in filtered}
    all_ids = {concept_id for concept_id, _term, _users in all_rows}

    assert concept_a_id in filtered_ids
    assert concept_b_id not in filtered_ids
    assert concept_a_id in all_ids
    assert concept_b_id in all_ids


def test_candidate_rows_priority_topics_sort_first():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(
            session,
            username=f"image_prefill_pri_{suffix}",
            email=f"image_prefill_pri_{suffix}@example.com",
        )
        topic_a = Topic(name=f"Pri A {suffix}", visibility=TopicVisibility.PUBLIC)
        topic_b = Topic(name=f"Pri B {suffix}", visibility=TopicVisibility.PUBLIC)
        session.add(topic_a)
        session.add(topic_b)
        session.flush()

        concept_a = Concept(user_id=user.id, term=f"aaa-{suffix}")
        concept_b = Concept(user_id=user.id, term=f"zzz-{suffix}")
        session.add(concept_a)
        session.add(concept_b)
        session.flush()

        session.add(ConceptTopic(concept_id=concept_a.id, topic_id=topic_a.id))
        session.add(ConceptTopic(concept_id=concept_b.id, topic_id=topic_b.id))
        session.commit()

        topic_b_id = topic_b.id
        concept_a_id = concept_a.id
        concept_b_id = concept_b.id

    with Session(engine) as session:
        rows = _candidate_rows(
            session,
            topics_only=None,
            priority_topics={topic_b_id},
        )

    ids = [concept_id for concept_id, _term, _users in rows]
    assert concept_a_id in ids
    assert concept_b_id in ids
    assert ids.index(concept_b_id) < ids.index(concept_a_id)


def test_resolve_topic_filter_accepts_id_and_name():
    suffix = uuid.uuid4().hex[:8]
    topic_name = f"Image Deck {suffix}"
    with Session(engine) as session:
        topic = Topic(name=topic_name, visibility=TopicVisibility.PUBLIC)
        session.add(topic)
        session.commit()
        session.refresh(topic)
        topic_id = topic.id

    with Session(engine) as session:
        by_id = resolve_topic_filter(session, [str(topic_id)])
        by_name = resolve_topic_filter(session, [topic_name])

    assert by_id == {topic_id}
    assert by_name == {topic_id}


def test_resolve_topic_filter_unknown_name_raises():
    with Session(engine) as session:
        with pytest.raises(ValueError, match="unknown topic name"):
            resolve_topic_filter(session, [f"Missing Topic {uuid.uuid4().hex}"])
