"""A short note on the scheduled run in progress (counts, language pairs), shown when hovering the
run in the admin's Ops page. The scheduler takes it when the job ends (lfd-jobs `summary=`)."""
from __future__ import annotations

from collections import Counter
from collections.abc import Mapping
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


def made_summary(made: Mapping[tuple[str, str], int]) -> Optional[str]:
    """What a prefill made, one line per group (a language, a language pair), most first:
    {("nl", "new"): 30, ("nl", "newer model"): 10} -> "nl: 40 · 30 new, 10 newer model"."""
    groups: dict[str, Counter[str]] = {}
    for (group, kind), n in made.items():
        if n:
            groups.setdefault(group, Counter())[kind] += n
    lines = []
    for group, kinds in sorted(groups.items(), key=lambda g: (-sum(g[1].values()), g[0])):
        parts = ", ".join(f"{n} {kind}" for kind, n in kinds.most_common())
        lines.append(f"{group}: {sum(kinds.values())} · {parts}" if len(kinds) > 1 else f"{group}: {parts}")
    return "\n".join(lines) or None
