"""Console / log batch summaries for grammar_breakdown prefill runs."""

from __future__ import annotations

import logging
from collections import Counter

logger = logging.getLogger(__name__)


def _combo_counts(
    rows: list[tuple[int, str, str, int, int]],
) -> Counter[tuple[str, str]]:
    """Count lemmas per (target_lang, native_lang) pair."""
    c: Counter[tuple[str, str]] = Counter()
    for r in rows:
        c[(r[1], r[2])] += 1
    return c


def _print_combo_breakdown(
    title: str,
    ctr: Counter[tuple[str, str]],
    *,
    log_key: str,
) -> None:
    if not ctr:
        print(f"{title} (none)", flush=True)
        logger.info("grammar_breakdown_prefill %s: empty", log_key)
        return
    print(title, flush=True)
    ordered = sorted(ctr.items(), key=lambda x: (-x[1], x[0][0], x[0][1]))
    payload: dict[str, int] = {}
    for (target, native), n in ordered:
        key = f"{target}->{native}"
        payload[key] = n
        print(f"  {target} -> {native}: {n}", flush=True)
    logger.info("grammar_breakdown_prefill %s: %s", log_key, payload)


def _queue_combo_counts(
    rows: list[tuple[int, str, str, int, int, int]],
) -> Counter[tuple[str, str]]:
    """Count queued candidate rows per (target_lang, explain_lang)."""
    c: Counter[tuple[str, str]] = Counter()
    for _lemma_id, target, explain, _lc, _uc, _source in rows:
        c[(target, explain)] += 1
    return c


def _print_source_mix(rows: list[tuple[int, str, str, int, int, int]]) -> None:
    direct = 0
    public = 0
    for _lemma_id, _target, _explain, _lc, _uc, source in rows:
        if source == 0:
            direct += 1
        else:
            public += 1
    print(
        f"Queue source mix: direct dictionary-visible={direct} | public enrichment={public}",
        flush=True,
    )


def _print_lemma_vs_card_rows(
    title: str,
    rows: list[tuple[str, str, int, int]],
    *,
    log_key: str,
) -> None:
    if not rows:
        print(f"{title} (none)", flush=True)
        logger.info("grammar_breakdown_prefill %s: empty", log_key)
        return
    print(title, flush=True)
    payload: dict[str, dict[str, int]] = {}
    for target, native, n_lem, n_cards in rows:
        key = f"{target}->{native}"
        payload[key] = {"distinct_lemmas": n_lem, "user_lemma_access_rows": n_cards}
        print(
            f"  {target} -> {native}: {n_lem} lemma(s) to generate  |  {n_cards} user–lemma row(s) "
            f"(dictionary visibility, all users this pair)",
            flush=True,
        )
    logger.info("grammar_breakdown_prefill %s: %s", log_key, payload)
