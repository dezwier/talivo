"""
Make theory cards (front, examples, visual and question bank) via the LLM, several per call.

The work list is ``course_service.queue.card_candidates`` (the admin Course tab's button makes
the same, in the same order): cards of each user pair's latest catalog generation, missing before
made by an older model, A1 before A2, pairs taking turns; never those of pairs no user
has (unless named with ``--pairs``). ``--max`` caps it; the cards it keeps are
grouped by pair, generation and level, in step order, and made ``--batch`` at a time (default 10,
at most 25) in one model request each, never resent, four requests at once. The valid cards of a batch are committed
together; a card the reply broke is made alone told its problems, one the reply left out alone
from scratch (two tries). A card that fails (its single try too,
a failed batch call, a database or model error) is skipped and the job goes on, and its
``card_failed_at`` puts it after all other work for a week (cleared when it is made).

Run from the api/ directory:
  python -m app.crons.jobs.theory_card --max 20
  python -m app.crons.jobs.theory_card --pairs en-lt --cefr A1 --batch 25 --max 25
  python -m app.crons.runner --job theory_card
"""
from __future__ import annotations

import argparse
import logging
from collections.abc import Callable
from concurrent.futures import FIRST_COMPLETED, Future, ThreadPoolExecutor, wait
from contextvars import ContextVar, copy_context
from dataclasses import dataclass
from datetime import datetime

from sqlalchemy import update
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import RunBreakdown, set_run_summary
from app.models.theory_card import TheoryCard
from app.services.ai_model_service import current_model
from app.services.course_service.card_generate import (
    BATCH_MAX,
    BatchResult,
    CardGenerationError,
    generate_batch,
    generate_card,
)
from app.services.course_service.pairs import parse_pair_stem
from app.services.course_service.queue import card_candidates, card_is_current

logger = logging.getLogger(__name__)

DEFAULT_MAX_CARDS = 100
DEFAULT_BATCH = 10
PARALLEL_CALLS = 4
POLL_SECONDS = 15.0


def _label(card: TheoryCard) -> str:
    return f"{card.native_language_code}-{card.learning_language_code} {card.cefr} step={card.step} {card.name}"


def _work(session: Session, *, pairs: list[str] | None, native: str | None, learning: str | None,
          cefr: list[str] | None) -> list[int]:
    stems = {f"{p.native}-{p.learning}" for p in (parse_pair_stem(s) for s in pairs or [])}
    natives = sorted({s.split("-")[0] for s in stems}) or ([native] if native else [])
    learnings = sorted({s.split("-")[1] for s in stems}) or ([learning] if learning else [])
    # Only the pairs and levels users are in; pairs named one by one are taken whole.
    ids = card_candidates(
        session, natives=natives, learnings=learnings, cefr=cefr or (), users_only=not stems,
    )
    if not stems:
        return ids
    keep = {
        card_id
        for card_id, n, t in session.exec(
            select(TheoryCard.id, TheoryCard.native_language_code, TheoryCard.learning_language_code)
            .where(TheoryCard.id.in_(ids))
        ).all()
        if f"{n}-{t}" in stems
    }
    return [i for i in ids if i in keep]


def _note_failure(session: Session, card_id: int) -> None:
    """After the rollback: the card failed now, in a commit of its own."""
    try:
        session.execute(update(TheoryCard).where(TheoryCard.id == card_id).values(card_failed_at=datetime.utcnow()))
        session.commit()
    except Exception as exc:  # noting a failure never stops the job
        session.rollback()
        logger.warning("Could not note the failure of theory card %s: %s", card_id, exc)


def batch_size(requested: int | None) -> int:
    """``--batch``: 1 to ``BATCH_MAX`` cards per call (None: the default)."""
    if requested is None:
        return DEFAULT_BATCH
    return max(1, min(int(requested), BATCH_MAX))


def group_batches(session: Session, ids: list[int], size: int) -> list[list[int]]:
    """``ids`` grouped by pair, generation and level (groups in the order they first appear),
    each in step order, in chunks of at most ``size``; an id with no card is a batch of its own."""
    rows = {
        int(r.id): r
        for r in session.exec(
            select(
                TheoryCard.id, TheoryCard.native_language_code, TheoryCard.learning_language_code,
                TheoryCard.generation, TheoryCard.cefr, TheoryCard.step,
            ).where(TheoryCard.id.in_(ids))  # type: ignore[attr-defined]
        ).all()
    }
    groups: dict[tuple, list[int]] = {}
    for card_id in ids:
        row = rows.get(card_id)
        key = (
            (row.native_language_code, row.learning_language_code, row.generation, row.cefr)
            if row is not None else ("gone", card_id)
        )
        if card_id not in groups.setdefault(key, []):
            groups[key].append(card_id)
    batches: list[list[int]] = []
    for members in groups.values():
        members.sort(key=lambda i: rows[i].step if i in rows else 0)
        batches.extend(members[i:i + size] for i in range(0, len(members), size))
    return batches


# What the run's `_make_cards` counted per level and pair, for `_finish` to put in the note.
_last_breakdown: ContextVar[RunBreakdown | None] = ContextVar("theory_card_breakdown", default=None)


class _Tally:
    def __init__(self) -> None:
        self.made = self.failed = self.errors = self.skipped = 0
        # made and failed per CEFR level and pair, for the run's note in Ops
        self.breakdown = RunBreakdown(current_model("text"))
        self.groups: dict[int, tuple[str, str]] = {}

    def count(self, card_id: int, ok: bool) -> None:
        level, pair = self.groups.get(card_id, ("no level", "—"))
        self.breakdown.add(level, pair, ok)


def _cost(usage: dict, share: int = 1) -> str:
    tokens = (usage.get("total_tokens", 0) or 0) / share
    cost = (usage.get("cost_usd", 0) or 0) / share
    return f"tokens={tokens:.0f} cost=${cost:.6f}"


def _short(text: str, most: int = 300) -> str:
    return text if len(text) <= most else text[: most - 3] + "..."


@dataclass
class _Outcome:
    """What one model call did, for the main thread to count and print. ``usage`` None: it failed
    (``why``; ``error``: not a card breaking its limits). ``batch``: the reply, for a batch call."""
    ids: list[int]
    usage: dict | None = None
    why: str = ""
    error: bool = False
    batch: BatchResult | None = None


def _call_one(card_id: int, problems: list[str] | None = None) -> _Outcome:
    """One card alone: with ``problems`` (its batch card broke them) one try told them, else
    two tries (also a card the batch reply left out)."""
    with Session(engine) as session:
        try:
            card = session.get(TheoryCard, card_id)
            usage = generate_card(session, card, problems) if problems else generate_card(session, card)
            card.card_failed_at = None
            session.add(card)
            session.commit()
            return _Outcome([card_id], usage)
        except CardGenerationError as exc:
            why, error = f"invalid card: {'; '.join(exc.problems)}", False
        except Exception as exc:  # one card never stops the others
            why, error = f"{type(exc).__name__}: {exc}", True
        session.rollback()
        _note_failure(session, card_id)
    return _Outcome([card_id], None, why, error)


def _call_batch(ids: list[int]) -> _Outcome:
    """One call for the cards; the valid ones are committed."""
    with Session(engine) as session:
        try:
            result = generate_batch(session, [session.get(TheoryCard, i) for i in ids])
            for card_id in result.made:
                session.get(TheoryCard, card_id).card_failed_at = None
            session.commit()
            return _Outcome(ids, dict(result.usage), batch=result)
        except Exception as exc:  # a failed call fails its cards, never the job
            why = f"batch call {type(exc).__name__}: {exc}"
        session.rollback()
        for card_id in ids:
            _note_failure(session, card_id)
    return _Outcome(ids, None, why, True)


def _report(outcome: _Outcome, labels: dict[int, str], tally: _Tally, ctx: PrefillRunContext) -> None:
    """Count and print a call's cards."""
    ids, usage, batch = outcome.ids, outcome.usage, outcome.batch
    if usage is None:
        for card_id in ids:
            tally.failed += 1
            tally.errors += int(outcome.error)
            tally.count(card_id, False)
            ctx.item_done(False)
            print(f"ERROR {labels[card_id]} {outcome.why}", flush=True)
        return
    if batch is not None:
        print(
            f"BATCH {labels[ids[0]]} +{len(ids) - 1}: {len(batch.made)} made, {len(batch.retry)} to make alone, "
            f"{_cost(usage)}",
            flush=True,
        )
        if batch.reply_shape:
            print(f"BATCH reply had no usable card: {batch.reply_shape}", flush=True)
    for card_id in ids if batch is None else batch.made:
        tally.made += 1
        tally.count(card_id, True)
        ctx.item_done(True)
        how = "" if batch is None else " (batch)"
        print(f"OK [{tally.made}] {labels[card_id]}{how} {_cost(usage, len(ids))}", flush=True)


def _to_make(session: Session, ids: list[int], tally: _Tally, ctx: PrefillRunContext, *,
             skip_current: bool) -> dict[int, str]:
    """The cards to make, with their labels; the others are counted and printed."""
    labels: dict[int, str] = {}
    for card_id in ids:
        card = session.get(TheoryCard, card_id)
        if card is None:
            tally.failed += 1
            tally.errors += 1
            ctx.item_done(False)
            print(f"ERROR card {card_id} is gone", flush=True)
        elif skip_current and card_is_current(card):
            tally.skipped += 1
            ctx.item_done(True)
            print(f"SKIP {_label(card)}: already made by the current model", flush=True)
        else:
            labels[card_id] = _label(card)
            tally.groups[card_id] = (card.cefr or "no level", f"{card.native_language_code} → {card.learning_language_code}")
    return labels


def _make_cards(
    session: Session, ids: list[int], ctx: PrefillRunContext, *, skip_current: bool = False,
    batch: int = DEFAULT_BATCH,
) -> tuple[int, int, int, int]:
    """Make the cards, ``batch`` per call (``group_batches``), ``PARALLEL_CALLS`` calls at once, each
    with a session of its own; returns (made, failed, errors, skipped): errors are the failures
    that were not a card breaking its limits; with ``skip_current``, cards the current model made
    are skipped (an admin run by ids, which may have been queued before they were made).

    While calls run, ``ctx`` is asked every ``POLL_SECONDS`` whether to stop, which also keeps an
    admin run's lease; once cancelled no further call starts, and the running ones are kept."""
    tally = _Tally()
    labels = _to_make(session, ids, tally, ctx, skip_current=skip_current)
    groups = group_batches(session, list(labels), batch_size(batch))
    session.rollback()  # no transaction stays open during the calls
    running: set[Future[_Outcome]] = set()
    cancelled = False
    with ThreadPoolExecutor(max_workers=PARALLEL_CALLS) as pool:
        def submit(call: Callable[..., _Outcome], *args: object) -> None:
            running.add(pool.submit(copy_context().run, call, *args))  # the run's chosen model goes along

        if not ctx.cancelled():
            for group in groups:
                if len(group) == 1:
                    submit(_call_one, group[0])
                else:
                    submit(_call_batch, group)
        elif groups:
            cancelled = True
        while running:
            finished, _ = wait(running, timeout=POLL_SECONDS, return_when=FIRST_COMPLETED)
            running -= finished
            if not cancelled and ctx.cancelled():
                cancelled = True
            if cancelled:
                running -= {future for future in running if future.cancel()}
            for future in finished:
                outcome = future.result()
                _report(outcome, labels, tally, ctx)
                if outcome.batch is None or cancelled:
                    continue
                for card_id, problems in outcome.batch.retry.items():
                    why = _short("; ".join(problems)) if problems else "missing from the reply"
                    print(f"  {labels[card_id]} alone: {why}", flush=True)
                    submit(_call_one, card_id, problems)
    if cancelled:
        print("Cancelled.", flush=True)
    _last_breakdown.set(tally.breakdown)
    return tally.made, tally.failed, tally.errors, tally.skipped


def _finish(ids: list[int], made: int, failed: int, errors: int, skipped: int) -> int:
    print(f"Done. made={made}, failed={failed}, skipped={skipped}", flush=True)
    breakdown = _last_breakdown.get()
    _last_breakdown.set(None)
    set_run_summary(
        f"{len(ids)} cards to make", f"made {made}, failed {failed}" + (f", skipped {skipped}" if skipped else ""),
        breakdown.table() if breakdown else None,
    )
    return 1 if errors else 0


def run_cards_job(
    *,
    ids: list[int] | None = None,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    cefr: list[str] | None = None,
    max_cards: int | None = DEFAULT_MAX_CARDS,
    batch: int | None = DEFAULT_BATCH,
    ctx: PrefillRunContext | None = None,
    skip_current: bool = False,
) -> int:
    """The nightly job. ``ids``: exactly these cards (``max_cards`` first ones of them).
    ``max_cards``: at most this many (0 makes none); None: no limit. ``batch``: cards per model
    call, 1 to 25 (more is capped at 25)."""
    try:
        for stem in pairs or []:
            parse_pair_stem(stem)
    except ValueError as exc:
        print(f"ERROR: {exc}")
        return 1
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    print(db_target_line(settings.database_url), flush=True)
    with Session(engine) as session:
        work = list(ids) if ids is not None else _work(
            session, pairs=pairs, native=native.strip().lower() if native else None,
            learning=learning.strip().lower() if learning else None, cefr=cefr,
        )
        if max_cards is not None:
            work = work[:max(0, max_cards)]
        if not work:
            print("No card to make (none needed, or max_cards is 0). Nothing to do.", flush=True)
            set_run_summary("0 cards to make")
            return 0
        size = batch_size(batch)
        if batch is not None and int(batch) > BATCH_MAX:
            print(f"--batch {batch} is capped at {BATCH_MAX}", flush=True)
        print(f"Cards: {len(work)}, at most {size} per call", flush=True)
        made, failed, errors, skipped = _make_cards(
            session, work, ctx or PrefillRunContext(), skip_current=skip_current, batch=size
        )
    return _finish(work, made, failed, errors, skipped)


def run_items_job(
    items: list[int],
    *,
    rerun: bool = False,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
) -> int:
    """An admin run (the Course tab's button): exactly these card ids, each unless the current
    model made it in the meantime, batched like the nightly run."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    return run_cards_job(ids=[int(i) for i in items], max_cards=None, ctx=ctx, skip_current=not rerun)


def main() -> int:
    parser = argparse.ArgumentParser(description="Make theory cards via the LLM")
    parser.add_argument("--pairs", nargs="*", default=None, metavar="NATIVE-LEARNING")
    parser.add_argument("--native", default=None, metavar="CODE")
    parser.add_argument("--learning", default=None, metavar="CODE")
    parser.add_argument("--cefr", nargs="*", default=None, metavar="LEVEL", help="Only these levels (A1 ...).")
    parser.add_argument("--max", "--max-cards", dest="max_cards", type=int, default=DEFAULT_MAX_CARDS)
    parser.add_argument(
        "--batch", type=int, default=DEFAULT_BATCH,
        help=f"Cards per model call (default {DEFAULT_BATCH}, at most {BATCH_MAX}).",
    )
    args = parser.parse_args()
    return run_cards_job(
        pairs=args.pairs or None, native=args.native, learning=args.learning, cefr=args.cefr or None,
        max_cards=args.max_cards, batch=args.batch,
    )


if __name__ == "__main__":
    raise SystemExit(main())
