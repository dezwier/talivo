"""Admin hook tests for grammar_breakdown_prefill."""
from contextlib import contextmanager
from unittest.mock import patch

from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs.grammar_breakdown_prefill.job import run
from app.crons.prefill_controls import PrefillRunContext


def _filter_allowlist(_session, ranked, allowlist):
    concept_by_lemma = {101: 1, 102: 2}
    if allowlist is None:
        return list(ranked)
    return [row for row in ranked if concept_by_lemma.get(row[0]) in allowlist]


@contextmanager
def _patched_grammar_queries(*, filter_allowlist=_filter_allowlist):
    patches = [
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job._pair_user_counts",
            return_value={("en", "nl"): 1},
        ),
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job._public_pair_user_counts",
            return_value={},
        ),
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job._lesson_counts_by_lemma_native",
            return_value={},
        ),
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job._invalid_breakdown_pairs_accessible",
            return_value=set(),
        ),
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job._fetch_missing_candidates",
            return_value=[(101, "en", "nl"), (102, "en", "nl")],
        ),
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job._fetch_public_deck_candidates",
            return_value=[],
        ),
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job._lemma_and_card_counts_missing_by_combo",
            return_value=({}, 0, 0),
        ),
        patch(
            "app.crons.jobs.grammar_breakdown_prefill.job.filter_lemma_rows_by_concept_allowlist",
            side_effect=filter_allowlist,
        ),
    ]
    started = [p.start() for p in patches]
    try:
        yield
    finally:
        for p in started:
            p.stop()


def test_run_respects_concept_allowlist_and_cancel():
    with _patched_grammar_queries():
        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                language_filter={"en"},
                topics_only=None,
                priority_topics=None,
                dry_run=True,
                concept_ids_allowlist={2},
            )
        assert stats["candidates"] == 1

        seen = {"count": 0}

        def _should_cancel() -> bool:
            seen["count"] += 1
            return seen["count"] > 1

        with Session(engine) as session:
            stats = run(
                session,
                max_items=10,
                language_filter={"en"},
                topics_only=None,
                priority_topics=None,
                dry_run=True,
                run_context=PrefillRunContext(should_cancel=_should_cancel),
            )
        assert stats.get("cancelled") is True
        assert stats["dry_run_list_len"] == 1
