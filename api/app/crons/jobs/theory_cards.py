"""
Make theory cards (front, visual and question bank) via the LLM, one card at a time.

The work list is ``course_service.queue.card_candidates`` (the admin Course tab's button makes
the same, in the same order): cards of each user pair's latest catalog generation, missing before
made by an older model, A1 before A2, pairs taking turns. A card is committed when it is made;
a card that fails (two bad answers, a database or model error) is skipped and the job goes on, and
its ``card_failed_at`` puts it after all other work for a week (cleared when it is made).

Run from the api/ directory:
  python -m app.crons.jobs.theory_cards --max 20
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
from app.services.course_service.card_generate import CardGenerationError, generate_card
from app.services.course_service.queue import card_candidates, card_is_current
from app.services.grammar_catalog_service.pair import parse_grammar_pair_stem

logger = logging.getLogger(__name__)

DEFAULT_MAX_CARDS = 100


def _label(card: TheoryCard) -> str:
    return f"{card.native_language_code}-{card.learning_language_code} {card.cefr} step={card.step} {card.name}"


def _work(session: Session, *, pairs: list[str] | None, native: str | None, learning: str | None,
          overwrite: bool) -> list[int]:
    stems = {f"{p.native}-{p.learning}" for p in (parse_grammar_pair_stem(s) for s in pairs or [])}
    natives = sorted({s.split("-")[0] for s in stems}) or ([native] if native else [])
    learnings = sorted({s.split("-")[1] for s in stems}) or ([learning] if learning else [])
    ids = card_candidates(session, natives=natives, learnings=learnings, overwrite=overwrite)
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


def _make_cards(
    session: Session, ids: list[int], ctx: PrefillRunContext, *, skip_current: bool = False
) -> tuple[int, int, int, int]:
    """Make each card in order; returns (made, failed, errors, skipped): errors are the failures
    that were not a card breaking its limits; with ``skip_current``, cards the current model made
    are skipped (an admin run by ids, which may have been queued before they were made)."""
    made = failed = errors = skipped = 0
    for card_id in ids:
        if ctx.cancelled():
            print("Cancelled.", flush=True)
            break
        card = session.get(TheoryCard, card_id)
        if card is None:
            failed += 1
            errors += 1
            ctx.item_done(False)
            print(f"ERROR card {card_id} is gone", flush=True)
            continue
        label = _label(card)
        if skip_current and card_is_current(card):
            skipped += 1
            ctx.item_done(True)
            print(f"SKIP {label}: already made by the current model", flush=True)
            continue
        try:
            usage = generate_card(session, card)
            card.card_failed_at = None
            session.add(card)
            session.commit()
        except CardGenerationError as exc:
            session.rollback()
            _note_failure(session, card_id)
            failed += 1
            ctx.item_done(False)
            print(f"ERROR {label} invalid card: {'; '.join(exc.problems)}", flush=True)
            continue
        except Exception as exc:  # one card never stops the others
            session.rollback()
            _note_failure(session, card_id)
            failed += 1
            errors += 1
            ctx.item_done(False)
            print(f"ERROR {label} {type(exc).__name__}: {exc}", flush=True)
            continue
        made += 1
        ctx.item_done(True)
        print(
            f"OK [{made}] {label} tokens={usage.get('total_tokens', 0)} "
            f"cost=${usage.get('cost_usd', 0) or 0:.6f}",
            flush=True,
        )
    return made, failed, errors, skipped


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
    max_cards: int | None = DEFAULT_MAX_CARDS,
    overwrite: bool = False,
    ctx: PrefillRunContext | None = None,
    skip_current: bool = False,
) -> int:
    """The nightly job. ``ids``: exactly these cards, in order. ``max_cards``: at most this many
    (0 makes none); None: no limit."""
    try:
        for stem in pairs or []:
            parse_grammar_pair_stem(stem)
    except ValueError as exc:
        print(f"ERROR: {exc}")
        return 1
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    print(db_target_line(settings.database_url), flush=True)
    with Session(engine) as session:
        work = list(ids) if ids is not None else _work(
            session, pairs=pairs, native=native.strip().lower() if native else None,
            learning=learning.strip().lower() if learning else None, overwrite=overwrite,
        )
        if max_cards is not None:
            work = work[:max(0, max_cards)]
        if not work:
            print("No card to make (none needed, or max_cards is 0). Nothing to do.", flush=True)
            set_run_summary("0 cards to make")
            return 0
        print(f"Cards: {len(work)}", flush=True)
        made, failed, errors, skipped = _make_cards(
            session, work, ctx or PrefillRunContext(), skip_current=skip_current
        )
    return _finish(work, made, failed, errors, skipped)


def run_items_job(
    items: list[int],
    *,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
) -> int:
    """An admin run (the Course tab's button): exactly these card ids, in order, each unless the
    current model made it in the meantime."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    return run_cards_job(ids=[int(i) for i in items], max_cards=None, ctx=ctx, skip_current=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="Make theory cards via the LLM")
    parser.add_argument("--pairs", nargs="*", default=None, metavar="NATIVE-LEARNING")
    parser.add_argument("--native", default=None, metavar="CODE")
    parser.add_argument("--learning", default=None, metavar="CODE")
    parser.add_argument("--overwrite", action="store_true", help="Also remake cards the current model made.")
    parser.add_argument("--max", "--max-cards", dest="max_cards", type=int, default=DEFAULT_MAX_CARDS)
    args = parser.parse_args()
    return run_cards_job(
        pairs=args.pairs or None, native=args.native, learning=args.learning,
        max_cards=args.max_cards, overwrite=args.overwrite,
    )


if __name__ == "__main__":
    raise SystemExit(main())
