"""Platform configuration: DB overrides with env/code defaults."""
from __future__ import annotations

import json
import logging
from datetime import datetime, timezone
from typing import Any, Optional

from sqlmodel import Session, select

from app.core.database import engine
from app.models.app_setting import AppSetting
from app.models.models import User
from app.services.platform_config import cache
from app.services.platform_config.registry import (
    REGISTRY,
    PlatformConfigKey,
    PlatformConfigMeta,
    meta_for_key,
)
from app.services.platform_config.schema import (
    exercise_flows_to_api_dict,
    validate_config_value,
)

_logger = logging.getLogger(__name__)


def _utcnow_naive() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _load_overrides_from_db(session: Session) -> dict[str, Any]:
    rows = session.exec(select(AppSetting)).all()
    overrides: dict[str, Any] = {}
    for row in rows:
        try:
            overrides[row.key] = json.loads(row.value_json)
        except json.JSONDecodeError:
            _logger.warning("Invalid JSON in app_setting for key=%s", row.key)
    return overrides


def _ensure_snapshot(session: Optional[Session] = None) -> dict[str, Any]:
    snap = cache.get_cached_snapshot()
    if snap is not None and not cache.snapshot_is_stale(snap):
        return snap.overrides

    own_session = session is None
    if own_session:
        session = Session(engine)
    try:
        overrides = _load_overrides_from_db(session)
        cache.set_cached_snapshot(overrides, cache.get_redis_version())
        return overrides
    finally:
        if own_session and session is not None:
            session.close()


def _default_for(meta: PlatformConfigMeta) -> Any:
    return meta.default_factory()


def get_raw(key: str | PlatformConfigKey) -> Any:
    """Return effective value for key (DB override or default)."""
    key_str = key.value if isinstance(key, PlatformConfigKey) else key
    meta = meta_for_key(key_str)
    overrides = _ensure_snapshot()
    if key_str in overrides:
        value = overrides[key_str]
    else:
        value = _default_for(meta)
    if key_str == PlatformConfigKey.CRON_JOBS.value and isinstance(value, dict):
        from app.crons.config import order_cron_jobs_config

        return order_cron_jobs_config(value)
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
    cache.reset_cache_for_tests()


def _serialize_for_storage(value: Any) -> str:
    return json.dumps(value, separators=(",", ":"), sort_keys=True)


def list_for_admin(session: Session) -> list[dict[str, Any]]:
    """Build admin list with default, effective, and override metadata."""
    overrides = _load_overrides_from_db(session)
    cache.set_cached_snapshot(overrides, cache.get_redis_version())

    usernames: dict[int, str] = {}
    user_ids = {
        row.updated_by_user_id
        for row in session.exec(select(AppSetting)).all()
        if row.updated_by_user_id is not None
    }
    if user_ids:
        users = session.exec(select(User).where(User.id.in_(user_ids))).all()
        usernames = {u.id: u.username for u in users if u.id is not None}

    items: list[dict[str, Any]] = []
    for enum_key, meta in REGISTRY.items():
        key = enum_key.value
        default = _default_for(meta)
        has_override = key in overrides
        effective = overrides[key] if has_override else default
        if enum_key == PlatformConfigKey.ENABLED_LANGUAGE_CODES and not has_override:
            from app.services.language_availability_service import all_language_codes

            effective = sorted(all_language_codes(session))
        if enum_key == PlatformConfigKey.CRON_JOBS:
            from app.crons.config import order_cron_jobs_config

            if isinstance(default, dict):
                default = order_cron_jobs_config(default)
            if isinstance(effective, dict):
                effective = order_cron_jobs_config(effective)
        row = session.get(AppSetting, key) if has_override else None
        items.append(
            {
                "key": key,
                "label": meta.label,
                "description": meta.description,
                "type": meta.value_type,
                "group": meta.group,
                "default": default,
                "effective": effective,
                "source": "override" if has_override else "default",
                "min_value": meta.min_value,
                "max_value": meta.max_value,
                "updated_at": row.updated_at.isoformat() if row else None,
                "updated_by_username": (
                    usernames.get(row.updated_by_user_id) if row and row.updated_by_user_id else None
                ),
            }
        )
    return items


def apply_patch(
    session: Session,
    updates: dict[str, Any],
    *,
    admin_user_id: int,
) -> list[dict[str, Any]]:
    """
    Apply partial config updates. None value deletes override (revert to default).
    Returns updated admin list items for changed keys.
    """
    if not updates:
        return list_for_admin(session)

    now = _utcnow_naive()
    for key, value in updates.items():
        meta_for_key(key)  # raises KeyError for unknown keys
        if value is None:
            row = session.get(AppSetting, key)
            if row is not None:
                session.delete(row)
            continue

        normalized = validate_config_value(key, value, session=session)
        row = session.get(AppSetting, key)
        payload = _serialize_for_storage(normalized)
        if row is None:
            session.add(
                AppSetting(
                    key=key,
                    value_json=payload,
                    updated_at=now,
                    updated_by_user_id=admin_user_id,
                )
            )
        else:
            row.value_json = payload
            row.updated_at = now
            row.updated_by_user_id = admin_user_id
            session.add(row)

    session.commit()
    cache.bump_redis_version()
    cache.reset_cache_for_tests()
    return list_for_admin(session)
