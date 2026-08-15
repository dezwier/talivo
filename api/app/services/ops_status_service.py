"""Cheap production snapshot: ARQ queues, DB pool, lemma indexes, cron last-run, hot paths."""
from __future__ import annotations

import logging
import time
from datetime import datetime, timezone
from typing import Any, Optional

from sqlalchemy import text

from app.core.database import db_url, engine
from app.core.request_metrics import hot_path_snapshot, snapshot as request_snapshot
from app.services.scheduled_cron_status_service import (
    build_scheduled_jobs_snapshot,
    scheduled_job_hints,
)

logger = logging.getLogger(__name__)

# Match app.worker.WorkerSettings (default) and AdminCronWorkerSettings.queue_name.
USER_ARQ_QUEUE = "arq:queue"
ADMIN_ARQ_QUEUE = "admin_cron"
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


async def _queue_waiting(arq_redis: Any, queue_name: str) -> Optional[int]:
    if arq_redis is None:
        return None
    try:
        return int(await arq_redis.zcard(queue_name))
    except Exception:
        logger.warning("ARQ zcard failed for %s", queue_name, exc_info=True)
        return None


def _hints(
    *,
    arq_redis: Any,
    user_waiting: Optional[int],
    admin_waiting: Optional[int],
    pool: dict[str, Any],
    lemma_indexes: dict[str, bool],
    scheduled_jobs: list[dict[str, Any]],
) -> list[dict[str, str]]:
    hints: list[dict[str, str]] = []
    if arq_redis is None:
        hints.append(
            {
                "code": "redis_disconnected",
                "severity": "warning",
                "message": (
                    "The waiting-job numbers are blank because the job inbox is not connected. "
                    "Heavy generate work may run on the same server as the app, which can make "
                    "the app feel slow. This is expected on a local machine, not in production."
                ),
            }
        )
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
    hints.extend(scheduled_job_hints(scheduled_jobs))
    return hints


async def build_ops_snapshot(arq_redis: Any) -> dict[str, Any]:
    user_waiting = await _queue_waiting(arq_redis, USER_ARQ_QUEUE)
    admin_waiting = await _queue_waiting(arq_redis, ADMIN_ARQ_QUEUE)
    pool = _pool_snapshot()
    lemma_indexes = _lemma_indexes()
    scheduled_jobs = build_scheduled_jobs_snapshot()
    traffic = request_snapshot()
    return {
        "captured_at": datetime.now(timezone.utc),
        "queue_mode": "redis" if arq_redis is not None else "in_process",
        "queues": {
            "user_waiting": user_waiting,
            "admin_cron_waiting": admin_waiting,
        },
        "pool": pool,
        "postgres": {
            "max_connections": _postgres_max_connections(),
            "topology_budget": TOPOLOGY_CONNECTION_BUDGET,
            "process_limit": pool.get("process_limit"),
        },
        "lemma_indexes": lemma_indexes,
        "scheduled_jobs": scheduled_jobs,
        "traffic": traffic,
        "hot_paths": hot_path_snapshot(),
        "hints": _hints(
            arq_redis=arq_redis,
            user_waiting=user_waiting,
            admin_waiting=admin_waiting,
            pool=pool,
            lemma_indexes=lemma_indexes,
            scheduled_jobs=scheduled_jobs,
        ),
    }
