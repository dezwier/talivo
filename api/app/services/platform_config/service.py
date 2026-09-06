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
    DEFAULT_GEMINI_CONVERSATION_MODEL,
    DEFAULT_GEMINI_CONVERSATION_STT_MODEL,
    DEFAULT_GEMINI_IMAGE_MODEL,
    REGISTRY,
    PlatformConfigKey,
    PlatformConfigMeta,
    meta_for_key,
)
from app.services.platform_config.schema import (
    DEFAULT_GEMINI_MODEL,
    exercise_flows_to_api_dict,
    is_valid_gemini_model_id,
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


def _coerce_gemini_model_id(raw: str, *, fallback: str = DEFAULT_GEMINI_MODEL) -> str:
    candidate = (raw or "").strip()
    if is_valid_gemini_model_id(candidate):
        return candidate
    resolved_fallback = (
        fallback if is_valid_gemini_model_id(fallback) else DEFAULT_GEMINI_MODEL
    )
    if candidate:
        _logger.warning(
            "Ignoring invalid Gemini model id %r; using %s",
            candidate,
            resolved_fallback,
        )
    return resolved_fallback


def get_gemini_model() -> str:
    return _coerce_gemini_model_id(get_str(PlatformConfigKey.GEMINI_MODEL))


def get_gemini_temperature() -> float:
    return get_float(PlatformConfigKey.GEMINI_TEMPERATURE)


def get_gemini_grammar_tag_model() -> str:
    """ArticleTag cron model; empty means use Lemma model."""
    override = get_str(PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL)
    if override:
        return _coerce_gemini_model_id(override, fallback=get_gemini_model())
    return get_gemini_model()


def get_gemini_grammar_tag_temperature() -> float:
    return get_float(PlatformConfigKey.GEMINI_GRAMMAR_TAG_TEMPERATURE)


_DEFAULT_GRAMMAR_ARTICLE_MODEL = "gemini-2.5-pro"
_LEITNER_REVIEW_BIN_KEYS = (
    PlatformConfigKey.LEITNER_REVIEW_BIN_1_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_2_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_3_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_4_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_5_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_6_HOURS,
    PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS,
)


def get_gemini_grammar_article_model() -> str:
    """Article cron model; empty means gemini-2.5-pro."""
    override = get_str(PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL)
    if override:
        return _coerce_gemini_model_id(override, fallback=_DEFAULT_GRAMMAR_ARTICLE_MODEL)
    return _DEFAULT_GRAMMAR_ARTICLE_MODEL


def get_gemini_grammar_article_temperature() -> float:
    return get_float(PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_TEMPERATURE)


def get_gemini_grammar_breakdown_model() -> str:
    """GrammarBreakdown model; empty means use Lemma model."""
    override = get_str(PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL)
    if override:
        return _coerce_gemini_model_id(override, fallback=get_gemini_model())
    return get_gemini_model()


def get_gemini_grammar_breakdown_temperature() -> float:
    return get_float(PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_TEMPERATURE)


def _remap_unavailable_conversation_model(model: str) -> str:
    """gemini-2.5-flash-lite 404s for new Gemini keys; use the current Flash-Lite."""
    key = (model or "").strip().lower()
    if key != "gemini-2.5-flash-lite":
        return model
    _logger.warning(
        "Conversation model %s is unavailable to new Gemini keys; using %s",
        model,
        DEFAULT_GEMINI_CONVERSATION_MODEL,
    )
    return DEFAULT_GEMINI_CONVERSATION_MODEL


def get_gemini_conversation_model() -> str:
    """Chat partner model; empty means gemini-3.1-flash-lite (not the lemma model)."""
    override = get_str(PlatformConfigKey.GEMINI_CONVERSATION_MODEL)
    if override:
        return _remap_unavailable_conversation_model(
            _coerce_gemini_model_id(
                override, fallback=DEFAULT_GEMINI_CONVERSATION_MODEL
            )
        )
    return DEFAULT_GEMINI_CONVERSATION_MODEL


def get_gemini_conversation_stt_model() -> str:
    """Talks STT model; empty means gemini-3.1-flash-lite."""
    override = get_str(PlatformConfigKey.GEMINI_CONVERSATION_STT_MODEL)
    if override:
        return _remap_unavailable_conversation_model(
            _coerce_gemini_model_id(
                override, fallback=DEFAULT_GEMINI_CONVERSATION_STT_MODEL
            )
        )
    return DEFAULT_GEMINI_CONVERSATION_STT_MODEL


def get_gemini_conversation_temperature() -> float:
    return get_float(PlatformConfigKey.GEMINI_CONVERSATION_TEMPERATURE)


def get_gemini_image_model() -> str:
    model = get_str(PlatformConfigKey.GEMINI_IMAGE_MODEL)
    if not model or model.lower().startswith("imagen-"):
        if model.lower().startswith("imagen-"):
            _logger.warning(
                "Image model %s is retired; using %s",
                model,
                DEFAULT_GEMINI_IMAGE_MODEL,
            )
        return DEFAULT_GEMINI_IMAGE_MODEL
    return model


def _resolved_effective_for_admin(enum_key: PlatformConfigKey, stored_effective: Any) -> Any | None:
    """Runtime value when it differs from the stored override/default shown in the admin form."""
    resolvers: dict[PlatformConfigKey, Any] = {
        PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL: get_gemini_grammar_tag_model,
        PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL: get_gemini_grammar_article_model,
        PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL: get_gemini_grammar_breakdown_model,
        PlatformConfigKey.GEMINI_CONVERSATION_MODEL: get_gemini_conversation_model,
        PlatformConfigKey.GEMINI_CONVERSATION_STT_MODEL: get_gemini_conversation_stt_model,
        PlatformConfigKey.GEMINI_IMAGE_MODEL: get_gemini_image_model,
    }
    resolver = resolvers.get(enum_key)
    if resolver is None:
        return None
    resolved = resolver()
    if resolved != stored_effective:
        return resolved
    return None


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
        resolved = _resolved_effective_for_admin(enum_key, effective)
        items.append(
            {
                "key": key,
                "label": meta.label,
                "description": meta.description,
                "type": meta.value_type,
                "group": meta.group,
                "default": default,
                "effective": effective,
                "resolved_effective": resolved,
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
