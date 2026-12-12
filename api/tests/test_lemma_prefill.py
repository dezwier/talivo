"""Tests for lemma_prefill candidate selection."""
import uuid
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

from factories import make_user
from sqlmodel import Session

from app.core.database import engine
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
from app.schemas.lemma import GenerateLemmasBatchResponse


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
        user = make_user(session, prefix="lemma_prefill")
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


def test_run_takes_the_admin_items_instead_of_its_own_candidates():
    with patch("app.crons.jobs.lemma_prefill._candidate_rows") as own:
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                language_filter=None,
                topic_filter=None,
                dry_run=True,
                items=[(2, "EN")],
            )
    own.assert_not_called()
    assert stats["candidates"] == 1


def test_run_prefill_job_aborts_without_openai_key(monkeypatch):
    monkeypatch.setattr(
        "app.crons.jobs.lemma_prefill.get_llm",
        lambda: SimpleNamespace(configured=False, model="gpt-5-mini"),
    )
    with patch("app.crons.jobs.lemma_prefill.run") as run_mock:
        assert run_prefill_job(max_items=5) == 1
    run_mock.assert_not_called()


def test_run_stops_after_max_items_failed_generations():
    rows = [(i, "en", 1, 1, 0) for i in range(1, 12)]
    empty = GenerateLemmasBatchResponse(lemmas=[], total_token_usage=None)
    fake_session = MagicMock()
    fake_session.exec.return_value.first.return_value = ("contribution", None, None)
    with patch("app.crons.jobs.lemma_prefill._candidate_rows", return_value=rows):
        with patch(
            "app.crons.jobs.lemma_prefill.run_batch_lemma_generation_sync",
            return_value=empty,
        ) as generate:
            with patch("app.crons.jobs.lemma_prefill.GENERATION_ATTEMPTS", 1), patch(
                "app.crons.jobs.lemma_prefill.lemma_needing_version", return_value=None,
            ), patch(
                "app.crons.jobs.lemma_prefill.generate_lemmas_batched_sync",
                return_value=(set(), None),
            ):
                stats = run(
                    fake_session,
                    max_items=3,
                    language_filter={"en"},
                    topic_filter=None,
                    dry_run=False,
                )
    assert stats["errors"] == 3
    assert stats["filled"] == 0
    assert stats["processed"] == 3
    assert generate.call_count == 3


def test_run_sends_cards_in_batches_and_retries_only_the_left_out_ones():
    rows = [(i, "lt", 1, 1, 0) for i in range(1, 6)]
    fake_session = MagicMock()
    fake_session.exec.return_value.first.return_value = ("word", None, None)
    one = GenerateLemmasBatchResponse(lemmas=[], total_token_usage=None)
    one.lemmas.append(MagicMock())
    with patch("app.crons.jobs.lemma_prefill._candidate_rows", return_value=rows), patch(
        "app.crons.jobs.lemma_prefill.lemma_needing_version", return_value=None,
    ), patch(
        "app.crons.jobs.lemma_prefill.generate_lemmas_batched_sync",
        return_value=({1, 2, 3, 4}, {"llm_calls": 1}),
    ) as batched, patch(
        "app.crons.jobs.lemma_prefill.run_batch_lemma_generation_sync", return_value=one
    ) as single:
        stats = run(fake_session, max_items=10, language_filter=None, topic_filter=None, dry_run=False)
    assert batched.call_count == 1
    language, cards = batched.call_args.args
    assert language == "lt" and [c.concept_id for c in cards] == [1, 2, 3, 4, 5]
    assert single.call_count == 1
    assert single.call_args.kwargs["concept_id"] == 5
    assert stats["filled"] == 5 and stats["errors"] == 0


def test_run_stops_at_once_when_openai_is_unavailable():
    from lfd_llm.client import LLMUnavailable

    from app.crons.summary import take_run_summary

    rows = [(i, "fr", 1, 1, 0) for i in range(1, 10)]
    fake_session = MagicMock()
    fake_session.exec.return_value.first.return_value = ("word", None, None)
    take_run_summary()
    with patch("app.crons.jobs.lemma_prefill._candidate_rows", return_value=rows), patch(
        "app.crons.jobs.lemma_prefill.lemma_needing_version", return_value=None,
    ), patch(
        "app.crons.jobs.lemma_prefill.generate_lemmas_batched_sync",
        side_effect=LLMUnavailable("OpenAI rate or credit limit: no credits remaining"),
    ) as batched, patch(
        "app.crons.jobs.lemma_prefill.run_batch_lemma_generation_sync",
    ) as single:
        stats = run(fake_session, max_items=50, language_filter=None, topic_filter=None, dry_run=False)
    assert batched.call_count == 1
    single.assert_not_called()
    assert stats["errors"] == 9 and stats["filled"] == 0
    summary = take_run_summary()
    assert "OpenAI unavailable" in summary and "no credits remaining" in summary
