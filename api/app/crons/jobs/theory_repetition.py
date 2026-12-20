"""
Judge the repetition ("once" or "drill") of catalog cards that have none: the cards made before
the catalog prompt judged it (app/services/course_service/repetition.py).

Run from the api/ directory:
  python -m app.crons.jobs.theory_repetition --learning fr
  python -m app.crons.jobs.theory_repetition --pairs en-fr nl-fr --dry-run
  python -m app.crons.runner --job theory_repetition

One model call per pair, generation and CEFR level (at most 100 cards), A1 first; each level is
stored as soon as it is judged, so a failed call loses only its own level. A card the answer
leaves out stays without one and is asked again on the next run; a card that has one is never
asked again (hand-judged ones included). Nothing to judge: nothing is called.
"""
from __future__ import annotations

import argparse
import logging
import sys

from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.summary import set_run_summary
from app.services.course_service.pairs import language_name, parse_pair_stem
from app.services.course_service.repetition import (
    Group,
    apply_judgements,
    build_repetition_prompt,
    judgements_from_llm_payload,
    unjudged_groups,
)
from app.services.llm_service import call_llm_json

_MAX_OUTPUT_TOKENS = 8192


def _judge(session: Session, group: Group, names: dict[str, str]) -> int:
    prompt = build_repetition_prompt(
        native_name=names[group.native], learning_name=names[group.learning], level=group.cefr,
        cards=group.cards,
    )
    data, _usage = call_llm_json(
        prompt=prompt,
        feature="theory_repetition",
        max_output_tokens=_MAX_OUTPUT_TOKENS,
        log_context=f"theory_repetition:{group.native}-{group.learning}:{group.generation}:{group.cefr}",
    )
    return apply_judgements(session, group.cards, judgements_from_llm_payload(data))


def run_repetition_job(
    *,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    dry_run: bool = False,
) -> int:
    """Judge the matching cards without a repetition: ``pairs`` (``en-fr``), else ``native``
    and/or ``learning``, else every pair. Returns 1 when a level failed, else 0."""
    try:
        chosen = [parse_pair_stem(p) for p in pairs or []]
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    print(db_target_line(settings.database_url), flush=True)
    natives = {p.native for p in chosen} or ({native.strip().lower()} if native else set())
    learnings = {p.learning for p in chosen} or ({learning.strip().lower()} if learning else set())
    wanted = {(p.native, p.learning) for p in chosen}
    judged = failed = 0
    errors: list[str] = []
    with Session(engine) as session:
        groups = [
            g for g in unjudged_groups(session, natives=natives, learnings=learnings)
            if not wanted or (g.native, g.learning) in wanted
        ]
        if not groups:
            print("No card without a repetition. Nothing to do.", flush=True)
            set_run_summary("0 cards to judge")
            return 0
        names: dict[str, str] = {}
        for group in groups:
            label = f"{group.native}-{group.learning} gen {group.generation} {group.cefr}"
            if dry_run:
                print(f"  DRY-RUN {label}: {len(group.cards)} cards (no LLM call, no write)", flush=True)
                continue
            try:
                for code in (group.native, group.learning):
                    names.setdefault(code, language_name(session, code))
                n = _judge(session, group, names)
                session.commit()
                judged += n
                print(f"  {label}: {n} of {len(group.cards)} judged", flush=True)
            except Exception as exc:
                session.rollback()
                failed += 1
                errors.append(f"{label}: {exc}")
                print(f"ERROR {label}: {exc}", flush=True)
    print(f"Done. judged={judged}, levels failed={failed}", flush=True)
    set_run_summary(
        f"judged={judged} cards in {len(groups) - failed} levels, failed={failed}",
        *(f"ERROR {err}" for err in errors[:8]),
    )
    return 1 if failed else 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--pairs", nargs="*", help="native-learning pairs, e.g. en-fr nl-fr")
    parser.add_argument("--native", help="only this native language")
    parser.add_argument("--learning", help="only this learning language")
    parser.add_argument("--dry-run", action="store_true", help="list what would be judged; no call, no write")
    args = parser.parse_args(argv)
    return run_repetition_job(pairs=args.pairs, native=args.native, learning=args.learning, dry_run=args.dry_run)


if __name__ == "__main__":
    sys.exit(main())
