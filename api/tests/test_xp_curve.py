"""RuneScape XP curve: level 2 = 83, level 99 = 13,034,431."""

from app.services.cefr_progress_service.xp_curve import (
    MAX_LEVEL,
    bar_fraction,
    level_for_xp,
    xp_for_level,
    xp_progress_parts,
)


def test_xp_for_level_matches_runescape():
    assert xp_for_level(1) == 0
    assert xp_for_level(2) == 83
    assert xp_for_level(99) == 13_034_431
    assert xp_for_level(100) == 13_034_431


def test_level_for_xp_boundaries():
    assert level_for_xp(0) == 1
    assert level_for_xp(82) == 1
    assert level_for_xp(83) == 2
    assert level_for_xp(13_034_430) == 98
    assert level_for_xp(13_034_431) == 99
    assert level_for_xp(99_999_999) == 99


def test_xp_curve_is_strictly_increasing_until_99():
    previous = -1
    for level in range(1, MAX_LEVEL + 1):
        current = xp_for_level(level)
        assert current > previous
        previous = current


def test_xp_progress_parts_and_bar():
    level, total, into, remaining = xp_progress_parts(0)
    assert (level, total, into, remaining) == (1, 0, 0, 83)
    assert bar_fraction(0) == 0

    level, total, into, remaining = xp_progress_parts(83)
    assert level == 2
    assert into == 0
    assert remaining == xp_for_level(3) - 83
    assert bar_fraction(83) == 0

    level, total, into, remaining = xp_progress_parts(13_034_431)
    assert level == 99
    assert remaining == 0
    assert bar_fraction(13_034_431) == 1
