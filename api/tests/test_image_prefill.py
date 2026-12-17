"""The image prefill job: how it makes its work list, quota and R2 aborts."""
from unittest.mock import patch

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs.image_prefill import (
    ImagePrefillMisconfiguredError,
    _is_quota_error,
    _short_generation_error,
    run,
)
from app.crons.prefill_controls import PrefillRunContext


@pytest.fixture(autouse=True)
def _no_retry_waits(monkeypatch):
    """A failed image is tried again at once, not after the run's real backoff."""
    monkeypatch.setattr("app.crons.jobs.image_prefill.GENERATION_RETRY_BACKOFF_SECONDS", 0)


def test_is_quota_error_detects_quota_messages():
    assert _is_quota_error(
        "Error code: 429 - You exceeded your current quota, please check your plan"
    )
    assert _is_quota_error("Quota exceeded for metric: predict_requests_per_model_per_day")
    assert not _is_quota_error("Connection timeout")
    assert not _is_quota_error("file missing at /data/assets/123.jpg")


def test_short_generation_error_collapses_provider_noise():
    raw = (
        "Failed to generate image: Error code: 503 - The server is overloaded or not ready yet.\n"
        "{'error': {'type': 'server_error'}}"
    )
    assert _short_generation_error(raw) == "503 service unavailable"
    assert _short_generation_error("The service is currently unavailable.") == (
        "503 service unavailable"
    )


def test_run_takes_the_admin_items_and_can_be_cancelled():
    with Session(engine) as session:
        stats = run(session, max_items=10, dry_run=True, items=[(2, "two")])
    assert stats["candidates"] == 1
    assert stats["dry_run_list_len"] == 1

    cancelled = {"count": 0}

    def _should_cancel() -> bool:
        cancelled["count"] += 1
        return cancelled["count"] > 1

    with Session(engine) as session:
        stats = run(
            session,
            max_items=10,
            items=[(10, "a"), (11, "b")],
            dry_run=True,
            run_context=PrefillRunContext(should_cancel=_should_cancel),
        )
    assert stats.get("cancelled") is True
    assert stats["dry_run_list_len"] == 1


def test_run_aborts_without_r2(monkeypatch):
    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: False)

    with Session(engine) as session:
        with pytest.raises(ImagePrefillMisconfiguredError, match="requires Cloudflare R2"):
            run(
                session,
                max_items=10,
                items=[(42, "apple")],
                dry_run=False,
            )


def test_run_aborts_without_boto3(monkeypatch):
    monkeypatch.setattr("app.crons.jobs.image_prefill.object_storage_enabled", lambda: True)
    monkeypatch.setattr("app.crons.jobs.image_prefill.boto3_importable", lambda: False)

    with Session(engine) as session:
        with pytest.raises(ImagePrefillMisconfiguredError, match="needs boto3"):
            run(
                session,
                max_items=10,
                items=[(42, "apple")],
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
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=_fake_generate,
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                items=[(42, "apple"), (43, "banana")],
                dry_run=False,
            )

    assert generate_calls == [42]
    assert stats["processed"] == 1
    assert stats["errors"] == 1
    assert stats["filled"] == 0


def test_run_continues_after_quota_error_on_one_concept(monkeypatch):
    quota_msg = (
        "Failed to generate image: Error code: 429 - You exceeded your current quota"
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
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=_fake_generate,
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                items=[(42, "apple"), (43, "banana")],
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
                items=[(concept_id, "see"), (50921, "come")],
                dry_run=False,
            )

    assert stats["skipped"] == 1
    assert stats["processed"] == 1
    assert stats["filled"] == 1
    assert generate_calls == [50921]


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
        "app.crons.jobs.image_prefill.generate_concept_image_logic",
        side_effect=_fake_generate,
    ):
        with Session(engine) as session:
            run(
                session,
                max_items=10,
                items=[(42, "apple")],
                dry_run=False,
            )

    out = capsys.readouterr().out
    assert '"apple" (42) · generating' in out
    assert '"apple" (42) · OK' in out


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
