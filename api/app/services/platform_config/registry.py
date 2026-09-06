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

# Gemini 3.1 Flash Image (Nano Banana 2). Imagen 4 Ultra was retired by Google.
DEFAULT_GEMINI_IMAGE_MODEL = "gemini-3.1-flash-image"
# Talks (Chat) defaults: cheapest current Flash-Lite. gemini-2.5-flash-lite 404s for
# new Gemini keys ("no longer available to new users"); remap in get_gemini_conversation_*.
DEFAULT_GEMINI_CONVERSATION_MODEL = "gemini-3.1-flash-lite"
DEFAULT_GEMINI_CONVERSATION_STT_MODEL = "gemini-3.1-flash-lite"

ConfigValueType = Literal["int", "float", "str", "json"]
ConfigGroup = Literal[
    "quotas",
    "ai",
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
    GEMINI_MODEL = "gemini_model"
    GEMINI_TEMPERATURE = "gemini_temperature"
    GEMINI_GRAMMAR_TAG_MODEL = "gemini_grammar_tag_model"
    GEMINI_GRAMMAR_TAG_TEMPERATURE = "gemini_grammar_tag_temperature"
    GEMINI_GRAMMAR_ARTICLE_MODEL = "gemini_grammar_article_model"
    GEMINI_GRAMMAR_ARTICLE_TEMPERATURE = "gemini_grammar_article_temperature"
    GEMINI_GRAMMAR_BREAKDOWN_MODEL = "gemini_grammar_breakdown_model"
    GEMINI_GRAMMAR_BREAKDOWN_TEMPERATURE = "gemini_grammar_breakdown_temperature"
    GEMINI_CONVERSATION_MODEL = "gemini_conversation_model"
    GEMINI_CONVERSATION_STT_MODEL = "gemini_conversation_stt_model"
    GEMINI_CONVERSATION_TEMPERATURE = "gemini_conversation_temperature"
    GEMINI_IMAGE_MODEL = "gemini_image_model"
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
    LATEST_APP_VERSION = "latest_app_version"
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
    # AI: models first, then temperatures (admin list order follows dict insertion order).
    PlatformConfigKey.GEMINI_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_MODEL,
        label="Lemma model",
        description="Default model for lemma generation and other text calls.",
        value_type="str",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_model),
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL,
        label="GrammarBreakdown model",
        description="Model for on-demand and cron grammar breakdown. Leave empty to use Lemma model.",
        value_type="str",
        group="ai",
        default_factory=lambda: "",
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL,
        label="Article model",
        description="Model for grammar_articles cron. Leave empty to use 2.5-pro default.",
        value_type="str",
        group="ai",
        default_factory=lambda: "",
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL,
        label="ArticleTag model",
        description="Model for grammar_tag_lemmas cron. Leave empty to use Lemma model.",
        value_type="str",
        group="ai",
        default_factory=lambda: "",
    ),
    PlatformConfigKey.GEMINI_IMAGE_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_IMAGE_MODEL,
        label="Image model",
        description="Gemini image model id for concept image generation (e.g. gemini-3.1-flash-image).",
        value_type="str",
        group="ai",
        default_factory=lambda: DEFAULT_GEMINI_IMAGE_MODEL,
    ),
    PlatformConfigKey.GEMINI_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_TEMPERATURE,
        label="Lemma temperature",
        description="Temperature for lemma generation and default text calls (0.0–2.0).",
        value_type="float",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_temperature),
        min_value=0.0,
        max_value=2.0,
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_TEMPERATURE,
        label="GrammarBreakdown temperature",
        description="Temperature for grammar breakdown generation (0.0–2.0).",
        value_type="float",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_temperature),
        min_value=0.0,
        max_value=2.0,
    ),
    PlatformConfigKey.GEMINI_CONVERSATION_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_CONVERSATION_MODEL,
        label="Chat conversation model",
        description="Model for the Chat partner. Leave empty to use gemini-3.1-flash-lite.",
        value_type="str",
        group="ai",
        default_factory=lambda: DEFAULT_GEMINI_CONVERSATION_MODEL,
    ),
    PlatformConfigKey.GEMINI_CONVERSATION_STT_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_CONVERSATION_STT_MODEL,
        label="Chat STT model",
        description="Gemini model for Talks speech-to-text. Leave empty to use gemini-3.1-flash-lite.",
        value_type="str",
        group="ai",
        default_factory=lambda: DEFAULT_GEMINI_CONVERSATION_STT_MODEL,
    ),
    PlatformConfigKey.GEMINI_CONVERSATION_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_CONVERSATION_TEMPERATURE,
        label="Chat conversation temperature",
        description="Temperature for Chat partner replies (0.0–2.0). Higher is more varied.",
        value_type="float",
        group="ai",
        default_factory=lambda: 0.8,
        min_value=0.0,
        max_value=2.0,
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_TEMPERATURE,
        label="Article temperature",
        description="Temperature for grammar_articles cron (0.0–2.0).",
        value_type="float",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_temperature),
        min_value=0.0,
        max_value=2.0,
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_TAG_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_TAG_TEMPERATURE,
        label="ArticleTag temperature",
        description="Temperature for grammar_tag_lemmas cron (0.0–2.0).",
        value_type="float",
        group="ai",
        default_factory=lambda: 0.0,
        min_value=0.0,
        max_value=2.0,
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
            "Oldest allowed major.minor line (e.g. 1.3.0). Patch releases on the "
            "same line (1.3.0, 1.3.1) are not blocked. Raise this to 1.4.0 after "
            "1.4 is live on both stores."
        ),
        value_type="str",
        group="app",
        default_factory=lambda: "1.3.0",
    ),
    PlatformConfigKey.LATEST_APP_VERSION: PlatformConfigMeta(
        key=PlatformConfigKey.LATEST_APP_VERSION,
        label="Latest app version",
        description=(
            "Current store major.minor line. Clients on an older line (1.3 vs 1.4) "
            "are blocked; 1.3.x patch builds are not. Set this after the new line "
            "is live on both stores."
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
