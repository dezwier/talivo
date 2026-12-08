"""Cheap production snapshot: job queues (lfd_jobs), DB pool, lemma indexes, hot paths.

The pool, Postgres and request figures are the shared lfd-api ones (``lfd_api.ops``).
"""
from __future__ import annotations

import logging
from typing import Any, Optional

from lfd_api.ops import hint_figure, pool_pressure, pool_snapshot
from lfd_api.ops import ops_figures as shared_ops_figures
from lfd_api.requests import RequestMetrics
from sqlalchemy import text

from app.core.database import db_url, engine

logger = logging.getLogger(__name__)

# Requests counted by lfd_api's RequestLog (app_factory); latency kept for these hot paths.
request_metrics = RequestMetrics(
    ("/api/v1/dictionary", "/api/v1/lessons/complete", "/api/v1/lessons/generate")
)

LEMMA_INDEX_NAMES = (
    "ix_lemma_concept_id_language_code",
    "ix_lemma_language_code",
)
# 1 API + 2 workers × (pool_size=10 + max_overflow=20). See docs/scaling-railway.md.
TOPOLOGY_CONNECTION_BUDGET = 90


def _lemma_indexes() -> dict[str, bool]:
    have: set[str] = set()
    try:
        with engine.connect() as conn:
            if db_url.startswith("sqlite"):
                rows = conn.execute(
                    text("SELECT name FROM sqlite_master WHERE type = 'index'")
                ).fetchall()
            else:
                rows = conn.execute(
                    text(
                        "SELECT indexname FROM pg_indexes WHERE tablename = 'lemma'"
                    )
                ).fetchall()
        have = {str(row[0]) for row in rows if row[0]}
    except Exception:
        logger.warning("Lemma index lookup failed", exc_info=True)
    return {name: name in have for name in LEMMA_INDEX_NAMES}


def _queue_waiting(queue_name: str) -> Optional[int]:
    """Jobs waiting (pending) on one lfd_jobs queue; None when the count fails."""
    from app.core.jobs import jobs

    try:
        return int(jobs.counts(queue_name).get("pending", 0))
    except Exception:
        logger.warning("lfd_jobs count failed for %s", queue_name, exc_info=True)
        return None


def _hints(
    *,
    user_waiting: Optional[int],
    admin_waiting: Optional[int],
    pool: dict[str, Any],
    lemma_indexes: dict[str, bool],
) -> list[dict[str, str]]:
    hints: list[dict[str, str]] = []
    if user_waiting is not None and user_waiting >= 1:
        severity = "warning" if user_waiting >= 20 else "info"
        hints.append(
            {
                "code": "scale_user_worker",
                "severity": severity,
                "message": (
                    f"{user_waiting} learner generate job(s) are waiting in line. "
                    "If that number stays up for several minutes, add another user worker "
                    "in Railway — not another copy of the API."
                ),
            }
        )
    if admin_waiting is not None and admin_waiting >= 1:
        hints.append(
            {
                "code": "admin_cron_waiting",
                "severity": "info",
                "message": (
                    f"{admin_waiting} admin batch job(s) are waiting. "
                    "If a prefill you started on the Cards tab seems stuck, open that cron panel."
                ),
            }
        )
    pressure = pool_pressure(pool)
    if pressure is not None:
        hints.append(pressure)
    missing = [name for name, present in lemma_indexes.items() if not present]
    if missing:
        hints.append(
            {
                "code": "missing_lemma_indexes",
                "severity": "error",
                "message": (
                    "Dictionary lookup shortcuts are missing, so word lookup can get slow as "
                    "the catalog grows. A deploy probably skipped the database update step."
                ),
            }
        )
    return hints


def ops_figures() -> list[dict[str, Any]]:
    """Talivo's own figures on the shared admin's Ops page (lfd-admin `ops_figures`).

    The job queue itself is shown there from lfd_jobs; these are what only Talivo knows:
    database connections, request speed on the hot paths, and what to do about them.
    """
    from app.core.jobs import ADMIN_QUEUE, USER_QUEUE

    pool = pool_snapshot(engine)
    figures = shared_ops_figures(
        engine, metrics=request_metrics, connection_budget=TOPOLOGY_CONNECTION_BUDGET, pool=pool
    )
    for hint in _hints(
        user_waiting=_queue_waiting(USER_QUEUE),
        admin_waiting=_queue_waiting(ADMIN_QUEUE),
        pool=pool,
        lemma_indexes=_lemma_indexes(),
    ):
        figures.append(hint_figure(hint))
    return figures
