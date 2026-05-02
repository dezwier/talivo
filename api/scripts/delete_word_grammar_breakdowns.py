"""
Delete cached grammar_breakdown rows for word lemmas only (entry_kind=word).

Use after changing the word breakdown schema so old caches can be regenerated.

Usage:
    cd api && python scripts/delete_word_grammar_breakdowns.py
    cd api && python scripts/delete_word_grammar_breakdowns.py --dry-run
"""
from __future__ import annotations

import argparse
import logging
import sys
from pathlib import Path

from sqlmodel import Session, select

API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from app.core.database import engine
from app.models.enums import LemmaEntryKind
from app.models.grammar_breakdown import GrammarBreakdown
from app.models.models import Lemma

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def _word_lemma_grammar_breakdown_rows(session: Session) -> list[GrammarBreakdown]:
    stmt = (
        select(GrammarBreakdown)
        .join(Lemma, GrammarBreakdown.lemma_id == Lemma.id)
        .where(Lemma.entry_kind == LemmaEntryKind.WORD)
    )
    return list(session.exec(stmt).all())


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Delete grammar_breakdown rows for lemmas with entry_kind=word."
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Count rows that would be deleted without deleting.",
    )
    args = parser.parse_args()

    with Session(engine) as session:
        rows = _word_lemma_grammar_breakdown_rows(session)
        n = len(rows)

        if args.dry_run:
            print(f"[dry-run] Would delete {n} grammar_breakdown row(s) for word lemmas.", flush=True)
            logger.info("dry-run: would delete %s rows", n)
            return 0

        if n == 0:
            print("No grammar_breakdown rows for word lemmas; nothing to do.", flush=True)
            return 0

        for row in rows:
            session.delete(row)
        session.commit()
        print(f"Deleted {n} grammar_breakdown row(s) for word lemmas.", flush=True)
        logger.info("deleted %s grammar_breakdown rows for word lemmas", n)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
