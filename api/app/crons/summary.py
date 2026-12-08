"""A short note on the scheduled run in progress (counts, language pairs), shown when hovering the
run in the admin's Ops page. The scheduler takes it when the job ends (lfd-jobs `summary=`)."""
from __future__ import annotations

from contextvars import ContextVar
from typing import Optional

SUMMARY_MAX_CHARS = 2000

_current_summary: ContextVar[Optional[str]] = ContextVar("cron_run_summary", default=None)


def set_run_summary(*parts: str | None) -> None:
    """Record the note for the cron run in progress: the non-empty lines of `parts`."""
    lines = [line.strip() for part in parts if part is not None for line in str(part).splitlines() if line.strip()]
    joined = "\n".join(lines)
    _current_summary.set(joined[:SUMMARY_MAX_CHARS] if joined else None)


def take_run_summary() -> Optional[str]:
    text = _current_summary.get()
    _current_summary.set(None)
    return text
