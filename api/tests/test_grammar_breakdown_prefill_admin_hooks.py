"""grammar_breakdown_prefill on the admin's items: progress per item, rerun overwrites."""
from unittest.mock import patch

from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs.grammar_breakdown_prefill.job import run
from app.crons.prefill_controls import PrefillRunContext


def test_admin_items_skip_the_nightly_candidate_queries_and_report_each_item():
    seen: list[bool] = []
    with patch("app.crons.jobs.grammar_breakdown_prefill.job._fetch_missing_candidates") as nightly, patch(
        "app.crons.jobs.grammar_breakdown_prefill.job.phrase_for_log", return_value="huis",
    ), patch(
        "app.crons.jobs.grammar_breakdown_prefill.job.generate_breakdowns_batched",
        return_value=({(101, "en")}, None),
    ) as batched, patch(
        "app.crons.jobs.grammar_breakdown_prefill.job.get_or_create_breakdown",
        side_effect=ValueError("no"),
    ):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                language_filter=None,
                topics_only=None,
                priority_topics=None,
                dry_run=False,
                run_context=PrefillRunContext(on_item=seen.append),
                items=[(101, "nl", "en"), (102, "nl", "en")],
                rerun=True,
            )
    nightly.assert_not_called()
    assert batched.call_args.kwargs == {"overwrite": True}
    assert batched.call_args.args[0] == [(101, "en"), (102, "en")]
    assert stats["filled"] == 1 and stats["errors"] == 1
    assert seen == [True, False]


def test_admin_items_can_be_cancelled():
    calls = {"n": 0}

    def _should_cancel() -> bool:
        calls["n"] += 1
        return calls["n"] > 1

    with patch("app.crons.jobs.grammar_breakdown_prefill.job.phrase_for_log", return_value="x"):
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                language_filter=None,
                topics_only=None,
                priority_topics=None,
                dry_run=True,
                run_context=PrefillRunContext(should_cancel=_should_cancel),
                items=[(1, "nl", "en"), (2, "nl", "en")],
            )
    assert stats.get("cancelled") is True
    assert stats["dry_run_list_len"] == 1
