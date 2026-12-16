"""
Make theory cards (front, examples, visual and question bank) via the LLM, several per call.

The work list is ``course_service.queue.card_candidates`` (the admin Course tab's button makes
the same, in the same order): cards of each user pair's latest catalog generation, missing before
made by an older model, A1 before A2, pairs taking turns. ``--max`` caps it; the cards it keeps are
grouped by pair, generation and level, in step order, and made ``--batch`` at a time (default 10,
at most 25) in one model request each, never resent. The valid cards of a batch are committed
together; a card the reply broke is made alone told its problems, one the reply left out alone
from scratch (two tries). A card that fails (its single try too,
a failed batch call, a database or model error) is skipped and the job goes on, and its
``card_failed_at`` puts it after all other work for a week (cleared when it is made).

Run from the api/ directory:
  python -m app.crons.jobs.theory_cards --max 20
  python -m app.crons.jobs.theory_cards --pairs en-lt --cefr A1 --batch 25 --max 25 --overwrite
  python -m app.crons.runner --job theory_cards
"""
from __future__ import annotations

import argparse
import logging
from collections.abc import Callable
from datetime import datetime

from sqlalchemy import update
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.models.theory_card import TheoryCard
from app.services.course_service.card_generate import (
    BATCH_MAX,
    CardGenerationError,
    generate_batch,
    generate_card,
)
from app.services.course_service.pairs import parse_pair_stem
from app.services.course_service.queue import card_candidates, card_is_current

logger = logging.getLogger(__name__)

DEFAULT_MAX_CARDS = 100
DEFAULT_BATCH = 10


def _label(card: TheoryCard) -> str:
    return f"{card.native_language_code}-{card.learning_language_code} {card.cefr} step={card.step} {card.name}"


def _work(session: Session, *, pairs: list[str] | None, native: str | None, learning: str | None,
          cefr: list[str] | None, overwrite: bool) -> list[int]:
    stems = {f"{p.native}-{p.learning}" for p in (parse_pair_stem(s) for s in pairs or [])}
    natives = sorted({s.split("-")[0] for s in stems}) or ([native] if native else [])
    learnings = sorted({s.split("-")[1] for s in stems}) or ([learning] if learning else [])
    ids = card_candidates(
        session, natives=natives, learnings=learnings, cefr=cefr or (), overwrite=overwrite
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


class _Tally:
    def __init__(self) -> None:
        self.made = self.failed = self.errors = self.skipped = 0


def _cost(usage: dict, share: int = 1) -> str:
    tokens = (usage.get("total_tokens", 0) or 0) / share
    cost = (usage.get("cost_usd", 0) or 0) / share
    return f"tokens={tokens:.0f} cost=${cost:.6f}"


def _short(text: str, most: int = 300) -> str:
    return text if len(text) <= most else text[: most - 3] + "..."


def _failed(session: Session, card_id: int, label: str, why: str, tally: _Tally, ctx: PrefillRunContext,
            *, error: bool) -> None:
    """After the rollback: count, note and print a failed card."""
    _note_failure(session, card_id)
    tally.failed += 1
    tally.errors += int(error)
    ctx.item_done(False)
    print(f"ERROR {label} {why}", flush=True)


def _make_one(session: Session, card_id: int, label: str, tally: _Tally, ctx: PrefillRunContext,
              problems: list[str] | None = None) -> None:
    """One card alone: with ``problems`` (its batch card broke them) one try told them, else
    today's two tries (also a card the batch reply left out)."""
    try:
        card = session.get(TheoryCard, card_id)
        usage = generate_card(session, card, problems) if problems else generate_card(session, card)
        card.card_failed_at = None
        session.add(card)
        session.commit()
    except CardGenerationError as exc:
        session.rollback()
        _failed(session, card_id, label, f"invalid card: {'; '.join(exc.problems)}", tally, ctx, error=False)
        return
    except Exception as exc:  # one card never stops the others
        session.rollback()
        _failed(session, card_id, label, f"{type(exc).__name__}: {exc}", tally, ctx, error=True)
        return
    tally.made += 1
    ctx.item_done(True)
    print(f"OK [{tally.made}] {label} {_cost(usage)}", flush=True)


def _make_batch(session: Session, ids: list[int], labels: dict[int, str], tally: _Tally,
                ctx: PrefillRunContext) -> None:
    """One call for the cards; the valid ones committed, each other one made alone."""
    try:
        result = generate_batch(session, [session.get(TheoryCard, i) for i in ids])
        for card_id in result.made:
            session.get(TheoryCard, card_id).card_failed_at = None
        session.commit()
    except Exception as exc:  # a failed call fails its cards, never the job
        session.rollback()
        for card_id in ids:
            _failed(session, card_id, labels[card_id], f"batch call {type(exc).__name__}: {exc}", tally, ctx,
                    error=True)
        return
    print(
        f"BATCH {labels[ids[0]]} +{len(ids) - 1}: {len(result.made)} made, {len(result.retry)} to make alone, "
        f"{_cost(result.usage)}",
        flush=True,
    )
    if result.reply_shape:
        print(f"BATCH reply had no usable card: {result.reply_shape}", flush=True)
    for card_id in result.made:
        tally.made += 1
        ctx.item_done(True)
        print(f"OK [{tally.made}] {labels[card_id]} (batch) {_cost(result.usage, len(ids))}", flush=True)
    for card_id, problems in result.retry.items():
        if ctx.cancelled():
            return  # the caller says so
        why = _short("; ".join(problems)) if problems else "missing from the reply"
        print(f"  {labels[card_id]} alone: {why}", flush=True)
        _make_one(session, card_id, labels[card_id], tally, ctx, problems)


def _make_cards(
    session: Session, ids: list[int], ctx: PrefillRunContext, *, skip_current: bool = False,
    batch: int = DEFAULT_BATCH,
) -> tuple[int, int, int, int]:
    """Make the cards, ``batch`` per call (``group_batches``); returns (made, failed, errors,
    skipped): errors are the failures that were not a card breaking its limits; with
    ``skip_current``, cards the current model made are skipped (an admin run by ids, which may
    have been queued before they were made)."""
    tally = _Tally()
    for group in group_batches(session, ids, batch_size(batch)):
        if ctx.cancelled():
            print("Cancelled.", flush=True)
            break
        labels: dict[int, str] = {}
        for card_id in group:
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
        todo = list(labels)
        if len(todo) == 1:
            _make_one(session, todo[0], labels[todo[0]], tally, ctx)
        elif todo:
            _make_batch(session, todo, labels, tally, ctx)
    return tally.made, tally.failed, tally.errors, tally.skipped


def _finish(ids: list[int], made: int, failed: int, errors: int, skipped: int) -> int:
    print(f"Done. made={made}, failed={failed}, skipped={skipped}", flush=True)
    set_run_summary(
        f"{len(ids)} cards to make", f"made {made}, failed {failed}" + (f", skipped {skipped}" if skipped else "")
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
    overwrite: bool = False,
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
            learning=learning.strip().lower() if learning else None, cefr=cefr, overwrite=overwrite,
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
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
    overwrite: bool = False,
) -> int:
    """An admin run (the Course tab's button): exactly these card ids, each unless the current
    model made it in the meantime (with ``overwrite``, a row's Remake: each one), batched like the
    nightly run."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    return run_cards_job(ids=[int(i) for i in items], max_cards=None, ctx=ctx, skip_current=not overwrite)


def main() -> int:
    parser = argparse.ArgumentParser(description="Make theory cards via the LLM")
    parser.add_argument("--pairs", nargs="*", default=None, metavar="NATIVE-LEARNING")
    parser.add_argument("--native", default=None, metavar="CODE")
    parser.add_argument("--learning", default=None, metavar="CODE")
    parser.add_argument("--cefr", nargs="*", default=None, metavar="LEVEL", help="Only these levels (A1 ...).")
    parser.add_argument("--overwrite", action="store_true", help="Also remake cards the current model made.")
    parser.add_argument("--max", "--max-cards", dest="max_cards", type=int, default=DEFAULT_MAX_CARDS)
    parser.add_argument(
        "--batch", type=int, default=DEFAULT_BATCH,
        help=f"Cards per model call (default {DEFAULT_BATCH}, at most {BATCH_MAX}).",
    )
    args = parser.parse_args()
    return run_cards_job(
        pairs=args.pairs or None, native=args.native, learning=args.learning, cefr=args.cefr or None,
        max_cards=args.max_cards, overwrite=args.overwrite, batch=args.batch,
    )


if __name__ == "__main__":
    raise SystemExit(main())
