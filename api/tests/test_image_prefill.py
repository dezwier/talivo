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


def test_run_aborts_on_railway_without_assets_publish_base_url(monkeypatch):
    monkeypatch.setenv("RAILWAY_ENVIRONMENT", "production")
    monkeypatch.setattr("app.core.config.settings.assets_publish_base_url", "")

    with patch(
        "app.crons.jobs.image_prefill._candidate_rows",
        return_value=[(42, "apple", 1)],
    ):
        with Session(engine) as session:
            with pytest.raises(ImagePrefillMisconfiguredError, match="ASSETS_PUBLISH_BASE_URL"):
                run(
                    session,
                    max_items=10,
                    topics_only=None,
                    priority_topics=None,
                    dry_run=False,
                )


def test_run_continues_after_gemini_quota_error_on_one_concept(tmp_path, monkeypatch):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir()
    monkeypatch.setattr("app.core.config.settings.assets_path", str(assets_dir))
    from app.utils import assets_utils

    assets_utils.reset_assets_directory_cache()

    quota_msg = (
        "Failed to generate image: Gemini API error: You exceeded your current quota"
    )
    generate_calls: list[int] = []

    def _fake_generate(_session, request, **kwargs):
        generate_calls.append(request.concept_id)
        if request.concept_id == 42:
            raise Exception(quota_msg)
        path = assets_dir / f"{request.concept_id}.jpg"
        path.write_bytes(b"ok")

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


def test_run_skips_concepts_that_already_have_on_disk_image(tmp_path, monkeypatch):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir()
    monkeypatch.setattr("app.core.config.settings.assets_path", str(assets_dir))
    from app.utils import assets_utils

    assets_utils.reset_assets_directory_cache()

    concept_id = 50920
    generate_calls: list[int] = []

    def _fake_generate(_session, request, **kwargs):
        generate_calls.append(request.concept_id)
        path = assets_dir / f"{request.concept_id}.jpg"
        path.write_bytes(b"new")
        return path

    # Image appears after candidate selection but before generation (race / assets sync).
    has_image_checks = iter([False, False, True, False])

    def _has_image(_concept_id: int) -> bool:
        return next(has_image_checks, True)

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
