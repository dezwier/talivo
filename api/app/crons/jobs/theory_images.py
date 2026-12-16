"""
Make theory card images from each card's visual, one card at a time.

The work list is ``course_service.queue.image_candidates`` (the admin Course tab's button makes
the same, in the same order): cards with content, without an image first. An image is committed
when it is made; a card whose image fails is logged, counted and skipped, and the job goes on, and
its ``image_failed_at`` puts it after all other work for a week (cleared when the image is made).
An image failure is expected (a refused prompt, a busy model): the job never exits 1 for one.

Run from the api/ directory:
  python -m app.crons.jobs.theory_images --max 20
  python -m app.crons.runner --job theory_images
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
from app.services.course_service.content import stored_content
from app.services.course_service.image import generate_card_image
from app.services.course_service.queue import image_candidates, image_is_current
from app.services.grammar_catalog_service.pair import parse_grammar_pair_stem

logger = logging.getLogger(__name__)

DEFAULT_MAX_IMAGES = 100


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


def _note_failure(session: Session, card_id: int) -> None:
    """After the rollback: the card's image failed now, in a commit of its own."""
    try:
        session.execute(update(TheoryCard).where(TheoryCard.id == card_id).values(image_failed_at=datetime.utcnow()))
        session.commit()
    except Exception as exc:  # noting a failure never stops the job
        session.rollback()
        logger.warning("Could not note the image failure of theory card %s: %s", card_id, exc)


def _skip_reason(card: TheoryCard) -> str | None:
    if image_is_current(card):
        return "already has an image by the current model"
    if stored_content(card.id, card.content) is None:
        return "has no content"
    return None


def _make_images(
    session: Session, ids: list[int], ctx: PrefillRunContext, *, recheck: bool = False
) -> tuple[int, int, int]:
    """Make each card's image in order; returns (made, failed, skipped). With ``recheck`` (an admin
    run by ids, queued earlier) a card that has a current image or no content is skipped."""
    made = failed = skipped = 0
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
        reason = _skip_reason(card) if recheck else None
        if reason:
            skipped += 1
            ctx.item_done(True)
            print(f"SKIP {label}: {reason}", flush=True)
            continue
        try:
            usage = generate_card_image(session, card)
            card.image_failed_at = None
            session.add(card)
            session.commit()
        except Exception as exc:  # one image never stops the others
            session.rollback()
            _note_failure(session, card_id)
            failed += 1
            ctx.item_done(False)
            print(f"ERROR {label} {type(exc).__name__}: {exc}", flush=True)
            continue
        made += 1
        ctx.item_done(True)
        print(f"OK [{made}] {label} cost=${usage.get('cost_usd', 0) or 0:.6f}", flush=True)
    return made, failed, skipped


def run_images_job(
    *,
    ids: list[int] | None = None,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    max_images: int | None = DEFAULT_MAX_IMAGES,
    rerun: bool = False,
    ctx: PrefillRunContext | None = None,
    recheck: bool = False,
) -> int:
    """The nightly job. ``ids``: exactly these cards, in order. ``max_images``: at most this many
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
            learning=learning.strip().lower() if learning else None, rerun=rerun,
        )
        if max_images is not None:
            work = work[:max(0, max_images)]
        if not work:
            print("No image to make (none needed, or max_images is 0). Nothing to do.", flush=True)
            set_run_summary("0 images to make")
            return 0
        print(f"Cards: {len(work)}", flush=True)
        made, failed, skipped = _make_images(session, work, ctx or PrefillRunContext(), recheck=recheck)
    print(f"Done. made={made}, failed={failed}, skipped={skipped}", flush=True)
    set_run_summary(
        f"{len(work)} images to make", f"made {made}, failed {failed}" + (f", skipped {skipped}" if skipped else "")
    )
    return 0


def run_items_job(
    items: list[int],
    *,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
) -> int:
    """An admin run (the Course tab's button): exactly these card ids, in order, each unless it got
    a current image or lost its content in the meantime."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    return run_images_job(ids=[int(i) for i in items], max_images=None, ctx=ctx, recheck=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="Make theory card images")
    parser.add_argument("--pairs", nargs="*", default=None, metavar="NATIVE-LEARNING")
    parser.add_argument("--native", default=None, metavar="CODE")
    parser.add_argument("--learning", default=None, metavar="CODE")
    parser.add_argument("--rerun", action="store_true", help="Also redo images another model made.")
    parser.add_argument("--max", "--max-images", dest="max_images", type=int, default=DEFAULT_MAX_IMAGES)
    args = parser.parse_args()
    return run_images_job(
        pairs=args.pairs or None, native=args.native, learning=args.learning,
        max_images=args.max_images, rerun=args.rerun,
    )


if __name__ == "__main__":
    raise SystemExit(main())
