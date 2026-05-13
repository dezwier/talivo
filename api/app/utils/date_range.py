"""Shared date-range parsing helpers for analytics/admin queries."""
from datetime import date, datetime, timedelta
from typing import Tuple


def parse_range(
    from_s: str | None,
    to_s: str | None,
) -> Tuple[datetime, datetime]:
    """Return [start, end) naive UTC datetimes for filtering created_at.

    Accepts ``YYYY-MM-DD`` strings; when ``from_s`` is missing, defaults to
    90 days back from ``to_s`` (or today). Raises ``ValueError`` for malformed
    input or inverted ranges.
    """
    try:
        if to_s:
            to_d = date.fromisoformat(to_s.strip()[:10])
        else:
            to_d = date.today()
        if from_s:
            from_d = date.fromisoformat(from_s.strip()[:10])
        else:
            from_d = to_d - timedelta(days=89)
    except ValueError as exc:
        raise ValueError("from and to must be YYYY-MM-DD") from exc
    if from_d > to_d:
        raise ValueError("from must be on or before to")
    start = datetime(from_d.year, from_d.month, from_d.day)
    end = datetime(to_d.year, to_d.month, to_d.day) + timedelta(days=1)
    return start, end
