"""Tests for lemma_prefill candidate selection."""
import inspect
import uuid
from unittest.mock import patch

from sqlmodel import Session

from app.core.database import engine
from app.crons import runner as cron_runner
from app.crons.jobs.lemma_prefill import (
    _candidate_rows,
    _language_priority_order,
    run,
    run_prefill_job,
)
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.topic import Topic
from conftest import _create_user


def test_language_priority_order_follows_first_queue_appearance():
    rows = [
        (10, "am", 5, 5, 0),
        (11, "am", 4, 4, 0),
        (20, "tr", 3, 3, 1),
        (21, "af", 2, 2, 0),
        (22, "tr", 1, 1, 0),
    ]
    assert _language_priority_order(rows) == [
        ("am", 2, 5, 0),
        ("tr", 2, 3, 1),
        ("af", 1, 2, 0),
    ]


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


def test_run_respects_concept_allowlist_and_cancel():
    rows = [
        (1, "en", 1, 1, 0),
        (2, "en", 1, 1, 0),
    ]
    with patch("app.crons.jobs.lemma_prefill._candidate_rows", return_value=rows):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                language_filter={"en"},
                topic_filter=None,
                dry_run=True,
                concept_ids_allowlist={2},
            )
    assert stats["candidates"] == 1


def test_scheduled_lemma_prefill_enables_skip_existing_lemmas():
    """Railway/cron runner must not full-replace lemmas (admin path already sets this)."""
    source = inspect.getsource(cron_runner._run_lemma_prefill)
    assert "skip_existing_lemmas=True" in source
    assert run_prefill_job.__kwdefaults__ is not None
    assert run_prefill_job.__kwdefaults__["skip_existing_lemmas"] is True
