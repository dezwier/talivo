"""Registry of platform-config keys, types, and defaults."""
from __future__ import annotations

from dataclasses import dataclass
from enum import Enum
from typing import Any, Callable, Literal, Optional

from app.core.config import settings
from app.services.platform_config.exercise_defaults import default_exercise_flows
from app.services.platform_config.progress_defaults import (
    default_cefr_milestones,
    default_xp_rewards,
)

ConfigValueType = Literal["int", "float", "str", "json"]
ConfigGroup = Literal[
    "quotas",
    "notifications",
    "exercise",
    "srs",
    "languages",
    "crons",
    "app",
    "progress",
]


class PlatformConfigKey(str, Enum):
    DAILY_LIMIT_FREE = "daily_limit_free"
    DAILY_LIMIT_SUBSCRIBER = "daily_limit_subscriber"
    WEEKLY_EXPORT_LIMIT_FREE = "weekly_export_limit_free"
    TOPIC_ISLANDS_LIMIT_FREE = "topic_islands_limit_free"
    AI_IMAGE_CAPTION_LIMIT_FREE = "ai_image_caption_limit_free"
    AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER = "ai_image_caption_limit_subscriber"
    CARDS_DUE_NOTIFY_THRESHOLD = "cards_due_notify_threshold"
    EXERCISE_FLOWS = "exercise_flows"
    LEITNER_REVIEW_BIN_1_HOURS = "leitner_review_bin_1_hours"
    LEITNER_REVIEW_BIN_2_HOURS = "leitner_review_bin_2_hours"
    LEITNER_REVIEW_BIN_3_HOURS = "leitner_review_bin_3_hours"
    LEITNER_REVIEW_BIN_4_HOURS = "leitner_review_bin_4_hours"
    LEITNER_REVIEW_BIN_5_HOURS = "leitner_review_bin_5_hours"
    LEITNER_REVIEW_BIN_6_HOURS = "leitner_review_bin_6_hours"
    LEITNER_REVIEW_BIN_7_HOURS = "leitner_review_bin_7_hours"
    LEITNER_REVIEW_BIN_8_PLUS_HOURS = "leitner_review_bin_8_plus_hours"
    LEITNER_GRADUATION_BIN = "leitner_graduation_bin"
    ENABLED_LANGUAGE_CODES = "enabled_language_codes"
    CRON_JOBS = "cron_jobs"
    MIN_APP_VERSION = "min_app_version"
    XP_REWARDS = "xp_rewards"
    CEFR_MILESTONES = "cefr_milestones"


@dataclass(frozen=True)
class PlatformConfigMeta:
    key: PlatformConfigKey
    label: str
    description: str
    value_type: ConfigValueType
    group: ConfigGroup
    default_factory: Callable[[], Any]
    min_value: Optional[float] = None
    max_value: Optional[float] = None


def _settings_default(getter: Callable[[], Any]) -> Callable[[], Any]:
    return getter


def _cron_jobs_default() -> dict[str, Any]:
    from app.crons.config import yaml_jobs_as_config_dict

    return yaml_jobs_as_config_dict()


REGISTRY: dict[PlatformConfigKey, PlatformConfigMeta] = {
    PlatformConfigKey.DAILY_LIMIT_FREE: PlatformConfigMeta(
        key=PlatformConfigKey.DAILY_LIMIT_FREE,
        label="Daily generation limit (free)",
        description="Max AI generations per day for free users: new card setup, lemma regen, or grammar breakdown each cost 1.",
        value_type="int",
        group="quotas",
        default_factory=_settings_default(lambda: settings.daily_limit_free),
        min_value=0,
        max_value=10_000,
    ),
    PlatformConfigKey.DAILY_LIMIT_SUBSCRIBER: PlatformConfigMeta(
        key=PlatformConfigKey.DAILY_LIMIT_SUBSCRIBER,
        label="Daily generation limit (subscriber)",
        description="Max AI generations per day for subscribers: card setup, lemma regen, or grammar breakdown each cost 1.",
        value_type="int",
        group="quotas",
        default_factory=_settings_default(lambda: settings.daily_limit_subscriber),
        min_value=0,
        max_value=10_000,
    ),
    PlatformConfigKey.WEEKLY_EXPORT_LIMIT_FREE: PlatformConfigMeta(
        key=PlatformConfigKey.WEEKLY_EXPORT_LIMIT_FREE,
        label="Weekly export limit (free)",
        description="Flashcard exports per week for free users.",
        value_type="int",
        group="quotas",
        default_factory=_settings_default(lambda: settings.weekly_export_limit_free),
        min_value=0,
        max_value=10_000,
    ),
    PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE: PlatformConfigMeta(
        key=PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE,
        label="Topic islands limit (free)",
        description="Max owned topic decks for free users.",
        value_type="int",
        group="quotas",
        default_factory=_settings_default(lambda: settings.topic_islands_limit_free),
        min_value=0,
        max_value=10_000,
    ),
    PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_FREE: PlatformConfigMeta(
        key=PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_FREE,
        label="AI image/caption limit (free)",
        description="AI image/caption generations per day for free users.",
        value_type="int",
        group="quotas",
        default_factory=_settings_default(lambda: settings.ai_image_caption_limit_free),
        min_value=0,
        max_value=10_000,
    ),
    PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER: PlatformConfigMeta(
        key=PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER,
        label="AI image/caption limit (subscriber)",
        description="AI image/caption generations per day for subscribers.",
        value_type="int",
        group="quotas",
        default_factory=_settings_default(lambda: settings.ai_image_caption_limit_subscriber),
        min_value=0,
        max_value=10_000,
    ),
    PlatformConfigKey.CARDS_DUE_NOTIFY_THRESHOLD: PlatformConfigMeta(
        key=PlatformConfigKey.CARDS_DUE_NOTIFY_THRESHOLD,
        label="Cards due notify threshold",
        description="Minimum due card count before cards-due notifications fire.",
        value_type="int",
        group="notifications",
        default_factory=lambda: 10,
        min_value=1,
        max_value=10_000,
    ),
    PlatformConfigKey.EXERCISE_FLOWS: PlatformConfigMeta(
        key=PlatformConfigKey.EXERCISE_FLOWS,
        label="Exercise flows",
        description="Lesson exercise sequences per flow (new, learned, practice_swipe, drawer_single).",
        value_type="json",
        group="exercise",
        default_factory=default_exercise_flows,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_1_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_1_HOURS,
        label="Review delay bin 1 (hours)",
        description="Hours until next review after completing bin 1.",
        value_type="int",
        group="srs",
        default_factory=lambda: 3,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_2_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_2_HOURS,
        label="Review delay bin 2 (hours)",
        description="Hours until next review after completing bin 2.",
        value_type="int",
        group="srs",
        default_factory=lambda: 12,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_3_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_3_HOURS,
        label="Review delay bin 3 (hours)",
        description="Hours until next review after completing bin 3.",
        value_type="int",
        group="srs",
        default_factory=lambda: 24,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_4_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_4_HOURS,
        label="Review delay bin 4 (hours)",
        description="Hours until next review after completing bin 4.",
        value_type="int",
        group="srs",
        default_factory=lambda: 48,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_5_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_5_HOURS,
        label="Review delay bin 5 (hours)",
        description="Hours until next review after completing bin 5.",
        value_type="int",
        group="srs",
        default_factory=lambda: 96,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_6_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_6_HOURS,
        label="Review delay bin 6 (hours)",
        description="Hours until next review after completing bin 6.",
        value_type="int",
        group="srs",
        default_factory=lambda: 168,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS,
        label="Review delay bin 7 (hours)",
        description="Hours until next review after completing bin 7.",
        value_type="int",
        group="srs",
        default_factory=lambda: 336,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS,
        label="Review delay bin 8 (hours)",
        description=(
            "Hours until next review after completing bin 8. Bins 9+ add the "
            "gap between bin 7 and bin 8 for each step."
        ),
        value_type="int",
        group="srs",
        default_factory=lambda: 672,
        min_value=1,
        max_value=24 * 365,
    ),
    PlatformConfigKey.LEITNER_GRADUATION_BIN: PlatformConfigMeta(
        key=PlatformConfigKey.LEITNER_GRADUATION_BIN,
        label="Graduation bin",
        description="Cards graduate when they reach this Leitner bin or higher.",
        value_type="int",
        group="srs",
        default_factory=lambda: 8,
        min_value=1,
        max_value=100,
    ),
    PlatformConfigKey.ENABLED_LANGUAGE_CODES: PlatformConfigMeta(
        key=PlatformConfigKey.ENABLED_LANGUAGE_CODES,
        label="Enabled teaching languages",
        description=(
            "Native and learning language options shown in the app. "
            "When unset, all languages in the catalog are enabled."
        ),
        value_type="json",
        group="languages",
        default_factory=lambda: None,
    ),
    PlatformConfigKey.CRON_JOBS: PlatformConfigMeta(
        key=PlatformConfigKey.CRON_JOBS,
        label="Scheduled cron jobs",
        description=(
            "Enable, schedule (UTC cron expression), and params for platform-scheduled jobs. "
            "Railway ticks every 15 minutes, so a job cannot run more often than that. "
            "Reset restores YAML defaults from crons.yaml."
        ),
        value_type="json",
        group="crons",
        default_factory=lambda: _cron_jobs_default(),
    ),
    PlatformConfigKey.MIN_APP_VERSION: PlatformConfigMeta(
        key=PlatformConfigKey.MIN_APP_VERSION,
        label="Minimum app version",
        description=(
            "Oldest version that may run (x.y.z, e.g. 1.4.0); older installs get a "
            "full-screen Update page. Raise it only once that version is live on "
            "both stores (learnfromdata shared/app_update/SPEC.md)."
        ),
        value_type="str",
        group="app",
        default_factory=lambda: "1.3.0",
    ),
    PlatformConfigKey.XP_REWARDS: PlatformConfigMeta(
        key=PlatformConfigKey.XP_REWARDS,
        label="XP rewards",
        description=(
            "XP granted for vocabulary, linguistics, and Talks events. "
            "Skill levels use the RuneScape curve (level 2 = 83 XP, 99 = 13,034,431)."
        ),
        value_type="json",
        group="progress",
        default_factory=default_xp_rewards,
    ),
    PlatformConfigKey.CEFR_MILESTONES: PlatformConfigMeta(
        key=PlatformConfigKey.CEFR_MILESTONES,
        label="CEFR milestones",
        description=(
            "Requirements to leave each CEFR band (A1 content unlocks A2, and so on). "
            "Unchecked 'all words/lessons' skips that gate. Exercise and Talks counts "
            "are per band."
        ),
        value_type="json",
        group="progress",
        default_factory=default_cefr_milestones,
    ),
}


def meta_for_key(key: str) -> PlatformConfigMeta:
    try:
        enum_key = PlatformConfigKey(key)
    except ValueError as exc:
        raise KeyError(f"Unknown platform config key: {key}") from exc
    return REGISTRY[enum_key]
