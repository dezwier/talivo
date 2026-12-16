"""
Make theory card images from each card's visual, one card at a time.

The work list is ``course_service.queue.image_candidates`` (the admin Course tab's button makes
the same, in the same order): cards with content, without an image first. An image is committed
when it is made; a card whose image fails is logged, counted and skipped, and the job goes on. An
image failure is expected (a refused prompt, a busy model): the job never exits 1 for one.

Run from the api/ directory:
  python -m app.crons.jobs.theory_images --max 20
  python -m app.crons.runner --job theory_images
"""
from __future__ import annotations

import argparse
import logging
from collections.abc import Callable

from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.models.theory_card import TheoryCard
from app.services.course_service.image import generate_card_image
from app.services.course_service.queue import image_candidates
from app.services.grammar_catalog_service.pair import parse_grammar_pair_stem

logger = logging.getLogger(__name__)

_DEFAULT_MAX_IMAGES = 100


def _label(card: TheoryCard) -> str:
    return f"{card.native_language_code}-{card.learning_language_code} {card.cefr} step={card.step} {card.name}"


def _work(session: Session, *, pairs: list[str] | None, native: str | None, learning: str | None,
          rerun: bool) -> list[int]:
    stems = {f"{p.native}-{p.learning}" for p in (parse_grammar_pair_stem(s) for s in pairs or [])}
    natives = sorted({s.split("-")[0] for s in stems}) or ([native] if native else [])
    learnings = sorted({s.split("-")[1] for s in stems}) or ([learning] if learning else [])
    ids = image_candidates(session, natives=natives, learnings=learnings, rerun=rerun)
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


def _make_images(session: Session, ids: list[int], ctx: PrefillRunContext) -> tuple[int, int]:
    """Make each card's image in order; returns (made, failed)."""
    made = failed = 0
    for card_id in ids:
        if ctx.cancelled():
            print("Cancelled.", flush=True)
            break
        card = session.get(TheoryCard, card_id)
        if card is None:
            failed += 1
            ctx.item_done(False)
            print(f"ERROR card {card_id} is gone", flush=True)
            continue
        label = _label(card)
        try:
            usage = generate_card_image(session, card)
            session.commit()
        except Exception as exc:  # one image never stops the others
            session.rollback()
            failed += 1
            ctx.item_done(False)
            print(f"ERROR {label} {type(exc).__name__}: {exc}", flush=True)
            continue
        made += 1
        ctx.item_done(True)
        print(f"OK [{made}] {label} cost=${usage.get('cost_usd', 0) or 0:.6f}", flush=True)
    return made, failed


def run_images_job(
    *,
    ids: list[int] | None = None,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    max_images: int | None = _DEFAULT_MAX_IMAGES,
    rerun: bool = False,
    ctx: PrefillRunContext | None = None,
) -> int:
    """The nightly job. ``ids``: exactly these cards, in order. 0 or None ``max_images``: no limit."""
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
            learning=learning.strip().lower() if learning else None, rerun=rerun,
        )
        if max_images:
            work = work[:max_images]
        if not work:
            print("No card needs an image. Nothing to do.", flush=True)
            set_run_summary("0 images to make")
            return 0
        print(f"Cards: {len(work)}", flush=True)
        made, failed = _make_images(session, work, ctx or PrefillRunContext())
    print(f"Done. made={made}, failed={failed}", flush=True)
    set_run_summary(f"{len(work)} images to make", f"made {made}, failed {failed}")
    return 0


def run_items_job(
    items: list[int],
    *,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
) -> int:
    """An admin run (the Course tab's button): exactly these card ids, in order."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    return run_images_job(ids=[int(i) for i in items], max_images=None, ctx=ctx)


def main() -> int:
    parser = argparse.ArgumentParser(description="Make theory card images")
    parser.add_argument("--pairs", nargs="*", default=None, metavar="NATIVE-LEARNING")
    parser.add_argument("--native", default=None, metavar="CODE")
    parser.add_argument("--learning", default=None, metavar="CODE")
    parser.add_argument("--rerun", action="store_true", help="Also redo images another model made.")
    parser.add_argument("--max", "--max-images", dest="max_images", type=int, default=_DEFAULT_MAX_IMAGES)
    args = parser.parse_args()
    return run_images_job(
        pairs=args.pairs or None, native=args.native, learning=args.learning,
        max_images=args.max_images, rerun=args.rerun,
    )


if __name__ == "__main__":
    raise SystemExit(main())
