"""Retry wrapper for cron candidate queries.

Long-running jobs hold a session across many statements, so a dropped
connection mid-run is expected rather than exceptional. Retries use a linear
backoff and roll the session back between attempts.
"""

import logging
import time
from typing import Any

from sqlalchemy.exc import OperationalError
from sqlmodel import Session

__all__ = ["exec_rows_with_retry"]

logger = logging.getLogger(__name__)


def exec_rows_with_retry(
    session: Session,
    stmt: Any,
    *,
    label: str,
    job_name: str,
    max_attempts: int,
) -> list[Any]:
    last_error: OperationalError | None = None
    for attempt in range(1, max_attempts + 1):
        try:
            return session.exec(stmt).all()
        except OperationalError as e:
            last_error = e
            logger.warning(
                "%s DB error during %s (attempt %s/%s): %s",
                job_name,
                label,
                attempt,
                max_attempts,
                e,
            )
            session.rollback()
            if attempt < max_attempts:
                time.sleep(0.5 * attempt)
    if last_error is not None:
        raise last_error
    return []
