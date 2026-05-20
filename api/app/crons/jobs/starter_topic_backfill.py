"""
One-time backfill: subscribe existing users to starter Oxford A1 topic decks.

Run from the api/ directory:
  python -m app.crons.jobs.starter_topic_backfill
  python -m app.crons.jobs.starter_topic_backfill --dry-run
"""

from __future__ import annotations

import argparse
import logging
import os

os.environ.setdefault("ENVIRONMENT", "development")

from sqlmodel import Session

from app.core.database import engine
from app.services.topic_service.default_subscriptions import backfill_default_topic_subscriptions

logger = logging.getLogger(__name__)


def run(*, dry_run: bool = False) -> int:
    with Session(engine) as session:
        result = backfill_default_topic_subscriptions(session, dry_run=dry_run)
        if not result.topic_ids:
            logger.warning("No starter topics found; nothing to backfill")
            return 0
        logger.info(
            "Starter topic backfill%s: topics=%s inserted=%s updated=%s",
            " (dry run)" if dry_run else "",
            list(result.topic_ids),
            result.inserted,
            result.updated,
        )
        return result.inserted + result.updated


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Backfill starter Oxford A1 topic subscriptions for existing users",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Report how many rows would change without writing",
    )
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO)
    run(dry_run=args.dry_run)
