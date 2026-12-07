"""Talivo's admin settings on the shared lfd-config (learnfromdata shared/config/SPEC.md).

Defaults come from env and code (registry.py); an admin's overrides live in `lfd_config`,
edited on the admin's Config page (lfd-admin). Every process sees a change within a minute.
"""
from __future__ import annotations

import logging
from dataclasses import replace
from functools import lru_cache
from typing import Any, Optional

from lfd_config import Config, Setting
from sqlmodel import Session

from app.core.database import engine
from app.services.platform_config.registry import REGISTRY, PlatformConfigKey, meta_for_key
from app.services.platform_config.schema import (
    exercise_flows_to_api_dict,
    validate_config_value,
)

_logger = logging.getLogger(__name__)


def _validate(key: str, value: Any) -> Any:
    with Session(engine) as session:
        return validate_config_value(key, value, session=session)


def _all_languages(value: Any) -> Any:
    """Unset means every language in the catalog: show them."""
    if value is not None:
        return value
    from app.services.language_availability_service import all_language_codes

    with Session(engine) as session:
        return sorted(all_language_codes(session))


def _ordered_jobs(value: Any) -> Any:
    from app.crons.config import order_cron_jobs_config

    return order_cron_jobs_config(value) if isinstance(value, dict) else value


def _setting(key: PlatformConfigKey, setting: Setting) -> Setting:
    extra: dict[str, Any] = {}
    if setting.type == "json":
        extra["validate"] = lambda value, k=key.value: _validate(k, value)
    if key == PlatformConfigKey.ENABLED_LANGUAGE_CODES:
        extra["display"] = _all_languages
    if key == PlatformConfigKey.CRON_JOBS:
        extra.update(display=_ordered_jobs, hidden=True)  # edited under Ops
    return replace(setting, **extra)


@lru_cache
def get_config() -> Config:
    return Config(engine, [_setting(key, setting) for key, setting in REGISTRY.items()])


def get_raw(key: str | PlatformConfigKey) -> Any:
    """The admin's value for key, else its default."""
    key_str = key.value if isinstance(key, PlatformConfigKey) else key
    meta_for_key(key_str)  # KeyError for unknown keys
    value = get_config().get(key_str)
    if key_str == PlatformConfigKey.CRON_JOBS.value:
        return _ordered_jobs(value)
    return value


def get_int(key: str | PlatformConfigKey) -> int:
    return int(get_raw(key))


def get_float(key: str | PlatformConfigKey) -> float:
    return float(get_raw(key))


def get_str(key: str | PlatformConfigKey) -> str:
    return str(get_raw(key)).strip()


_LEITNER_REVIEW_BIN_KEYS = (
    PlatformConfigKey.LEITNER_REVIEW_BIN_1_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_2_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_3_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_4_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_5_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_6_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS,
)


def get_cards_due_notify_threshold() -> int:
    return get_int(PlatformConfigKey.CARDS_DUE_NOTIFY_THRESHOLD)


def get_exercise_flows() -> dict[str, list[dict[str, Any]]]:
    raw = get_raw(PlatformConfigKey.EXERCISE_FLOWS)
    return exercise_flows_to_api_dict(raw)


def get_leitner_review_intervals_hours() -> list[int]:
    """Review interval hours for bins 1..7."""
    return [get_int(key) for key in _LEITNER_REVIEW_BIN_KEYS]


def get_leitner_review_bin_8_plus_hours() -> int:
    return get_int(PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS)


def get_leitner_review_interval_hours_for_bin(bin_number: int) -> int:
    """Review interval hours by resulting bin (bin <= 0 treated as 1).

    Bins 1..7 use direct per-bin values. Bin 8 uses the configured bin-8 value;
    each higher bin adds the gap between bin 7 and bin 8 (e.g. if that gap is
    2 weeks, bin 9 is bin 8 + 2 weeks, bin 10 is bin 9 + 2 weeks, etc.).
    """
    intervals = get_leitner_review_intervals_hours()
    if bin_number <= 1:
        return intervals[0]
    if bin_number <= len(intervals):
        return intervals[bin_number - 1]
    bin_8_hours = get_leitner_review_bin_8_plus_hours()
    step_hours = bin_8_hours - intervals[-1]
    extra_bins = bin_number - len(intervals)
    return bin_8_hours + (extra_bins - 1) * step_hours


def get_leitner_graduation_bin() -> int:
    return get_int(PlatformConfigKey.LEITNER_GRADUATION_BIN)


def get_xp_rewards() -> dict[str, Any]:
    from app.services.platform_config.schema import XpRewardsConfig

    raw = get_raw(PlatformConfigKey.XP_REWARDS)
    return XpRewardsConfig.model_validate(raw).model_dump(mode="python")


def get_cefr_milestones() -> dict[str, Any]:
    from app.services.platform_config.schema import CefrMilestonesConfig

    raw = get_raw(PlatformConfigKey.CEFR_MILESTONES)
    return CefrMilestonesConfig.model_validate(raw).model_dump(mode="python")


def get_exercise_config(
    card_mode: str, lesson_flow: Optional[str] = None
) -> list[dict[str, Any]]:
    flows = get_exercise_flows()
    if lesson_flow == "drawer_single":
        return list(flows["drawer_single"])
    if lesson_flow == "practice_swipe":
        return list(flows["practice_swipe"])
    if card_mode == "new":
        return list(flows["new"])
    if card_mode == "learned":
        return list(flows["learned"])
    raise ValueError(f"Invalid card_mode: {card_mode}. Must be 'new' or 'learned'")


def reset_cache_for_tests() -> None:
    get_config().refresh()


def apply_patch(
    session: Optional[Session],
    updates: dict[str, Any],
    *,
    admin_user_id: Optional[int] = None,
) -> None:
    """Set settings in code (crons, tests); None resets one. Raises ValueError (ConfigError).
    The admin changes them through lfd-admin's Config page."""
    del session  # lfd-config writes in its own transaction
    get_config().update(updates, by=None if admin_user_id is None else f"user:{admin_user_id}")
