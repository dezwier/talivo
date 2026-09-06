"""RuneScape skill XP curve: level 1 = 0 XP, level 99 = 13,034,431 XP."""

from __future__ import annotations

import math
from typing import Tuple

MAX_LEVEL = 99


def _cumulative_xp_for_level(level: int) -> int:
    """XP required to *reach* ``level`` (level 1 is 0)."""
    if level <= 1:
        return 0
    total = 0
    for n in range(1, level):
        total += math.floor(n + 300 * (2 ** (n / 7.0)))
    return math.floor(total / 4)


XP_TABLE: Tuple[int, ...] = tuple(
    _cumulative_xp_for_level(level) for level in range(0, MAX_LEVEL + 1)
)


def xp_for_level(level: int) -> int:
    """Cumulative XP needed to stand at ``level`` (clamped to 1…99)."""
    if level <= 1:
        return 0
    if level >= MAX_LEVEL:
        return XP_TABLE[MAX_LEVEL]
    return XP_TABLE[level]


def level_for_xp(xp: int) -> int:
    """Highest level whose cumulative threshold is met. Always 1…99."""
    amount = max(0, int(xp))
    level = 1
    for candidate in range(1, MAX_LEVEL + 1):
        if amount >= XP_TABLE[candidate]:
            level = candidate
        else:
            break
    return level


def xp_progress_parts(xp: int) -> Tuple[int, int, int, int]:
    """Return ``(level, xp, xp_into_level, xp_to_next)``.

    ``xp_to_next`` is 0 at level 99. ``xp`` is the stored total (not clamped).
    """
    amount = max(0, int(xp))
    level = level_for_xp(amount)
    into = amount - XP_TABLE[level]
    if level >= MAX_LEVEL:
        return MAX_LEVEL, amount, into, 0
    span_end = XP_TABLE[level + 1]
    return level, amount, into, span_end - amount


def bar_fraction(xp: int) -> float:
    """Fraction of the current level filled; 1.0 at level 99."""
    amount = max(0, int(xp))
    level = level_for_xp(amount)
    if level >= MAX_LEVEL:
        return 1.0
    span = XP_TABLE[level + 1] - XP_TABLE[level]
    if span <= 0:
        return 1.0
    into = amount - XP_TABLE[level]
    ratio = into / span
    if ratio <= 0:
        return 0.0
    return 1.0 if ratio >= 1 else ratio
