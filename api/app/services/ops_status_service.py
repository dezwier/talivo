"""Cheap production snapshot: job queues (lfd_jobs), DB pool, lemma indexes, hot paths."""
from __future__ import annotations

import logging
import time
from typing import Any, Optional

from sqlalchemy import text

from app.core.database import db_url, engine
from app.core.request_metrics import hot_path_snapshot
from app.core.request_metrics import snapshot as request_snapshot

logger = logging.getLogger(__name__)

LEMMA_INDEX_NAMES = (
    "ix_lemma_concept_id_language_code",
    "ix_lemma_language_code",
)
# 1 API + 2 workers × (pool_size=10 + max_overflow=20). See docs/scaling-railway.md.
TOPOLOGY_CONNECTION_BUDGET = 90
_MAX_CONN_TTL_S = 60.0
_max_conn_cache: Optional[tuple[float, Optional[int]]] = None


def _pool_snapshot() -> dict[str, Any]:
    pool = engine.pool
    try:
        size = pool.size() if hasattr(pool, "size") else None
        checkedout = pool.checkedout() if hasattr(pool, "checkedout") else None
        overflow = pool.overflow() if hasattr(pool, "overflow") else None
        checkedin = pool.checkedin() if hasattr(pool, "checkedin") else None
        max_overflow = getattr(pool, "_max_overflow", None)
        process_limit = None
        if isinstance(size, int) and isinstance(max_overflow, int) and max_overflow >= 0:
            process_limit = size + max_overflow
        return {
            "size": size,
            "checkedout": checkedout,
            "overflow": overflow,
            "checkedin": checkedin,
            "process_limit": process_limit,
        }
    except Exception:
        logger.warning("Could not read SQLAlchemy pool stats", exc_info=True)
        return {
            "size": None,
            "checkedout": None,
            "overflow": None,
            "checkedin": None,
            "process_limit": None,
        }


def _postgres_max_connections() -> Optional[int]:
    global _max_conn_cache
    if db_url.startswith("sqlite"):
        return None
    now = time.monotonic()
    if _max_conn_cache is not None:
        cached_at, cached_value = _max_conn_cache
        if now - cached_at < _MAX_CONN_TTL_S:
            return cached_value
    try:
        with engine.connect() as conn:
            value = conn.execute(text("SHOW max_connections")).scalar()
        parsed = int(value) if value is not None else None
    except Exception:
        logger.warning("SHOW max_connections failed", exc_info=True)
        parsed = None
    _max_conn_cache = (now, parsed)
    return parsed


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
    checkedout = pool.get("checkedout")
    process_limit = pool.get("process_limit")
    if (
        isinstance(checkedout, int)
        and isinstance(process_limit, int)
        and process_limit > 0
        and checkedout / process_limit >= 0.8
    ):
        hints.append(
            {
                "code": "pool_pressure",
                "severity": "warning",
                "message": (
                    "This server is using most of its database connections. "
                    "That usually means some requests are slow, not that you need more API copies. "
                    "Check the speed table further down this page."
                ),
            }
        )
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

    pool = _pool_snapshot()
    limit = pool.get("process_limit") or pool.get("size")
    figures: list[dict[str, Any]] = [
        {
            "label": "Database connections",
            "value": f"{pool.get('checkedout') if pool.get('checkedout') is not None else '?'} / {limit or '?'}",
            "hint": "in use by this API copy",
        },
        {
            "label": "Postgres max connections",
            "value": _postgres_max_connections() or "?",
            "hint": f"all services together may use {TOPOLOGY_CONNECTION_BUDGET}",
        },
    ]
    traffic = request_snapshot()
    figures.append({"label": "Requests since start", "value": traffic.get("json_n", 0), "hint": f"{traffic.get('assets_n', 0)} file requests"})
    for prefix, stats in hot_path_snapshot().items():
        if stats.get("n"):
            figures.append({"label": f"{prefix} (p95)", "value": f"{stats['p95_ms']} ms", "hint": f"{stats['n']} requests, slowest {stats['max_ms']} ms"})
    for hint in _hints(
        user_waiting=_queue_waiting(USER_QUEUE),
        admin_waiting=_queue_waiting(ADMIN_QUEUE),
        pool=pool,
        lemma_indexes=_lemma_indexes(),
    ):
        figures.append({"label": hint["severity"].capitalize(), "value": hint["code"].replace("_", " "), "hint": hint["message"]})
    return figures
