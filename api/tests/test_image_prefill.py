"""Tests for image_prefill candidate selection and quota abort."""
import uuid
from unittest.mock import patch

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs.image_prefill import (
    ImagePrefillMisconfiguredError,
    _candidate_rows,
    _is_gemini_quota_error,
    _short_generation_error,
    run,
)
from app.crons.prefill_controls import PrefillRunContext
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


def test_short_generation_error_collapses_gemini_noise():
    raw = (
        "Failed to generate image: Gemini API error: Image generation failed with the following "
        "error: Fail to execute model for flow_id: flow-vertex-juno-v1-5\n"
        "Error: [monitoring=main-model]"
    )
    assert _short_generation_error(raw) == "503 service unavailable"
    assert _short_generation_error("Gemini API error: The service is currently unavailable.") == (
        "503 service unavailable"
    )


def test_run_respects_concept_allowlist_and_cancel():
    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(1, "one", 1), (2, "two", 1), (3, "three", 1)],
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                topics_only=None,
                priority_topics=None,
                dry_run=True,
                concept_ids_allowlist={2},
            )
    assert stats["candidates"] == 1
    assert stats["dry_run_list_len"] == 1

    cancelled = {"count": 0}

    def _should_cancel() -> bool:
        cancelled["count"] += 1
        return cancelled["count"] > 1

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(10, "a", 1), (11, "b", 1)],
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                topics_only=None,
                priority_topics=None,
                dry_run=True,
                run_context=PrefillRunContext(should_cancel=_should_cancel),
            )
    assert stats.get("cancelled") is True
    assert stats["dry_run_list_len"] == 1


def test_run_aborts_without_r2(monkeypatch):
    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: False)

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(42, "apple", 1)],
    ):
        with Session(engine) as session:
            with pytest.raises(ImagePrefillMisconfiguredError, match="requires Cloudflare R2"):
                run(
                    session,
                    max_items=10,
                    topics_only=None,
                    priority_topics=None,
                    dry_run=False,
                )


def test_run_aborts_without_boto3(monkeypatch):
    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.boto3_importable", lambda: False)

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(42, "apple", 1)],
    ):
        with Session(engine) as session:
            with pytest.raises(ImagePrefillMisconfiguredError, match="needs boto3"):
                run(
                    session,
                    max_items=10,
                    topics_only=None,
                    priority_topics=None,
                    dry_run=False,
                )


def test_run_stops_after_missing_boto3_without_retrying(monkeypatch):
    generate_calls: list[int] = []

    def _fake_generate(_session, request, **kwargs):
        generate_calls.append(request.concept_id)
        raise ModuleNotFoundError("boto3")

    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.boto3_importable", lambda: True)
    monkeypatch.setattr(
        "app.crons.jobs.image_prefill.concept_image_served_to_apps",
        lambda _id: False,
    )

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(42, "apple", 1), (43, "banana", 1)],
    ), patch(
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=_fake_generate,
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                topics_only=None,
                priority_topics=None,
                dry_run=False,
            )

    assert generate_calls == [42]
    assert stats["processed"] == 1
    assert stats["errors"] == 1
    assert stats["filled"] == 0


def test_run_continues_after_gemini_quota_error_on_one_concept(monkeypatch):
    quota_msg = (
        "Failed to generate image: Gemini API error: You exceeded your current quota"
    )
    generate_calls: list[int] = []

    def _fake_generate(_session, request, **kwargs):
        generate_calls.append(request.concept_id)
        if request.concept_id == 42:
            raise Exception(quota_msg)

    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.boto3_importable", lambda: True)
    monkeypatch.setattr(
        "app.crons.jobs.image_prefill.concept_image_served_to_apps",
        lambda _id: False,
    )
    monkeypatch.setattr(
        "app.crons.jobs.image_prefill.concept_image_write_confirmed",
        lambda _id: True,
    )

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(42, "apple", 1), (43, "banana", 1)],
    ), patch(
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=_fake_generate,
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                topics_only=None,
                priority_topics=None,
                dry_run=False,
            )

    assert stats["filled"] == 1
    assert stats["errors"] == 1
    assert stats["processed"] == 2
    assert generate_calls[0] == 42
    assert 43 in generate_calls


def test_run_skips_concepts_that_already_have_r2_image(monkeypatch):
    concept_id = 50920
    generate_calls: list[int] = []

    def _fake_generate(_session, request, **kwargs):
        generate_calls.append(request.concept_id)

    has_image_checks = iter([True, False])

    def _has_image(_concept_id: int) -> bool:
        return next(has_image_checks, True)

    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.boto3_importable", lambda: True)
    monkeypatch.setattr(
        "app.crons.jobs.image_prefill.concept_image_write_confirmed",
        lambda _id: True,
    )

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(concept_id, "see", 11), (50921, "come", 11)],
    ), patch(
        "app.crons.jobs.image_prefill.concept_image_served_to_apps",
        side_effect=_has_image,
    ), patch(
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=_fake_generate,
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                topics_only=None,
                priority_topics=None,
                dry_run=False,
            )

    assert stats["skipped"] == 1
    assert stats["processed"] == 1
    assert stats["filled"] == 1
    assert generate_calls == [50921]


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


def test_run_logs_one_line_before_and_after_each_image(monkeypatch, capsys):
    def _fake_generate(_session, request, **kwargs):
        return None

    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.boto3_importable", lambda: True)
    monkeypatch.setattr(
        "app.crons.jobs.image_prefill.concept_image_served_to_apps",
        lambda _id: False,
    )
    monkeypatch.setattr(
        "app.crons.jobs.image_prefill.concept_image_write_confirmed",
        lambda _id: True,
    )

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(42, "apple", 3)],
    ), patch(
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=_fake_generate,
    ):
        with Session(engine) as session:
            run(
                session,
                max_items=10,
                topics_only=None,
                priority_topics=None,
                dry_run=False,
            )

    out = capsys.readouterr().out
    assert '"apple" (42) users=3 · generating' in out
    assert '"apple" (42) users=3 · OK' in out


def test_run_prefill_job_keyboard_interrupt_prints_summary(monkeypatch, capsys):
    from app.crons.jobs.image_prefill import run_prefill_job

    def _raise_interrupt(*_args, **_kwargs):
        raise KeyboardInterrupt

    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.boto3_importable", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.run", _raise_interrupt)
    code = run_prefill_job(max_items=1, dry_run=True)
    assert code == 130
    out = capsys.readouterr().out
    assert "image_prefill: starting" in out
    assert "status: interrupted" in out
