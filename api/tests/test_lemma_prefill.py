"""The lemma prefill job: its work list and how it makes it."""
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs.lemma_prefill import run, run_prefill_job
from app.schemas.lemma import GenerateLemmasBatchResponse


def test_a_scheduled_run_makes_what_the_generate_button_would(monkeypatch):
    """Without the admin's items the job lists its work like the Cards tab (prefill_scope)."""
    monkeypatch.setattr(
        "app.crons.jobs.lemma_prefill.get_llm",
        lambda: SimpleNamespace(configured=True, model="gpt-5-mini"),
    )
    with patch(
        "app.crons.jobs.lemma_prefill.scheduled_items", return_value=[(2, "nl")],
    ) as listed, patch("app.crons.jobs.lemma_prefill.run", return_value={"filled": 0}) as run_mock:
        assert run_prefill_job(max_items=5, topics=["A1.1 Vocab"], languages=["nl"]) == 0
    listed.assert_called_once_with("lemma", topics=["A1.1 Vocab"], languages=["nl"])
    assert run_mock.call_args.kwargs["items"] == [(2, "nl")]
    assert run_mock.call_args.kwargs["label"] == "scheduled"


def test_an_unknown_topic_stops_the_scheduled_run(monkeypatch):
    monkeypatch.setattr(
        "app.crons.jobs.lemma_prefill.get_llm",
        lambda: SimpleNamespace(configured=True, model="gpt-5-mini"),
    )
    with patch("app.crons.jobs.lemma_prefill.scheduled_items", side_effect=ValueError("unknown topic")), patch(
        "app.crons.jobs.lemma_prefill.run",
    ) as run_mock:
        assert run_prefill_job(max_items=5, topics=["Nope"]) == 1
    run_mock.assert_not_called()


def test_run_lists_the_admin_items_in_a_dry_run():
    with Session(engine) as session:
        stats = run(session, max_items=10, dry_run=True, items=[(2, "EN")])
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
    rows = [(i, "en") for i in range(1, 12)]
    empty = GenerateLemmasBatchResponse(lemmas=[], total_token_usage=None)
    fake_session = MagicMock()
    fake_session.exec.return_value.first.return_value = ("contribution", None, None)
    with patch(
        "app.crons.jobs.lemma_prefill.run_batch_lemma_generation_sync", return_value=empty,
    ) as generate, patch("app.crons.jobs.lemma_prefill.GENERATION_ATTEMPTS", 1), patch(
        "app.crons.jobs.lemma_prefill.lemma_needing_version", return_value=None,
    ), patch(
        "app.crons.jobs.lemma_prefill.generate_lemmas_batched_sync", return_value=(set(), None),
    ):
        stats = run(fake_session, max_items=3, items=rows)
    assert stats["errors"] == 3
    assert stats["filled"] == 0
    assert stats["processed"] == 3
    assert generate.call_count == 3


def test_run_sends_cards_in_batches_and_retries_only_the_left_out_ones():
    rows = [(i, "lt") for i in range(1, 6)]
    fake_session = MagicMock()
    fake_session.exec.return_value.first.return_value = ("word", None, None)
    one = GenerateLemmasBatchResponse(lemmas=[], total_token_usage=None)
    one.lemmas.append(MagicMock())
    with patch(
        "app.crons.jobs.lemma_prefill.lemma_needing_version", return_value=None,
    ), patch(
        "app.crons.jobs.lemma_prefill.generate_lemmas_batched_sync",
        return_value=({1, 2, 3, 4}, {"llm_calls": 1}),
    ) as batched, patch(
        "app.crons.jobs.lemma_prefill.run_batch_lemma_generation_sync", return_value=one
    ) as single:
        stats = run(fake_session, max_items=10, items=rows)
    assert batched.call_count == 1
    language, cards = batched.call_args.args
    assert language == "lt" and [c.concept_id for c in cards] == [1, 2, 3, 4, 5]
    assert single.call_count == 1
    assert single.call_args.kwargs["concept_id"] == 5
    assert stats["filled"] == 5 and stats["errors"] == 0


def test_run_stops_at_once_when_openai_is_unavailable():
    from lfd_llm.client import LLMUnavailable

    from app.crons.summary import take_run_summary

    rows = [(i, "fr") for i in range(1, 10)]
    fake_session = MagicMock()
    fake_session.exec.return_value.first.return_value = ("word", None, None)
    take_run_summary()
    with patch(
        "app.crons.jobs.lemma_prefill.lemma_needing_version", return_value=None,
    ), patch(
        "app.crons.jobs.lemma_prefill.generate_lemmas_batched_sync",
        side_effect=LLMUnavailable("OpenAI rate or credit limit: no credits remaining"),
    ) as batched, patch(
        "app.crons.jobs.lemma_prefill.run_batch_lemma_generation_sync",
    ) as single:
        stats = run(fake_session, max_items=50, items=rows)
    assert batched.call_count == 1
    single.assert_not_called()
    assert stats["errors"] == 9 and stats["filled"] == 0
    summary = take_run_summary()
    assert "OpenAI unavailable" in summary and "no credits remaining" in summary
