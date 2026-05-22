"""Registry of platform-config keys, types, and defaults."""
from __future__ import annotations

from dataclasses import dataclass
from enum import Enum
from typing import Any, Callable, Literal, Optional

from app.core.config import settings
from app.services.platform_config.exercise_defaults import default_exercise_flows

ConfigValueType = Literal["int", "float", "str", "json"]
ConfigGroup = Literal["quotas", "ai", "notifications", "exercise"]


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
    GEMINI_IMAGE_MODEL = "gemini_image_model"
    CARDS_DUE_NOTIFY_THRESHOLD = "cards_due_notify_threshold"
    EXERCISE_FLOWS = "exercise_flows"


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
        label="Gemini model",
        description="Default Gemini model id for text generation.",
        value_type="str",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_model),
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL,
        label="Gemini grammar-tag model",
        description="Model for grammar_tag_lemmas cron. Leave empty to use the default Gemini model above.",
        value_type="str",
        group="ai",
        default_factory=lambda: "",
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL,
        label="Gemini grammar-article model",
        description="Model for grammar_articles cron. Leave empty to use gemini-2.5-pro.",
        value_type="str",
        group="ai",
        default_factory=lambda: "",
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL,
        label="Gemini grammar-breakdown model",
        description="Model for on-demand and cron grammar breakdown. Leave empty to use the default Gemini model above.",
        value_type="str",
        group="ai",
        default_factory=lambda: "",
    ),
    PlatformConfigKey.GEMINI_IMAGE_MODEL: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_IMAGE_MODEL,
        label="AI image generation model",
        description="Imagen model id for concept image generation (e.g. imagen-4.0-ultra-generate-001).",
        value_type="str",
        group="ai",
        default_factory=lambda: "imagen-4.0-ultra-generate-001",
    ),
    PlatformConfigKey.GEMINI_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_TEMPERATURE,
        label="Gemini temperature",
        description="Generation temperature (0.0–2.0).",
        value_type="float",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_temperature),
        min_value=0.0,
        max_value=2.0,
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_TAG_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_TAG_TEMPERATURE,
        label="Gemini grammar-tag temperature",
        description="Temperature for grammar_tag_lemmas cron (0.0–2.0). Lower values are more deterministic.",
        value_type="float",
        group="ai",
        default_factory=lambda: 0.0,
        min_value=0.0,
        max_value=2.0,
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_TEMPERATURE,
        label="Gemini grammar-article temperature",
        description="Temperature for grammar_articles cron (0.0–2.0).",
        value_type="float",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_temperature),
        min_value=0.0,
        max_value=2.0,
    ),
    PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_TEMPERATURE: PlatformConfigMeta(
        key=PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_TEMPERATURE,
        label="Gemini grammar-breakdown temperature",
        description="Temperature for grammar breakdown generation (0.0–2.0).",
        value_type="float",
        group="ai",
        default_factory=_settings_default(lambda: settings.gemini_temperature),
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
}


def meta_for_key(key: str) -> PlatformConfigMeta:
    try:
        enum_key = PlatformConfigKey(key)
    except ValueError as exc:
        raise KeyError(f"Unknown platform config key: {key}") from exc
    return REGISTRY[enum_key]
