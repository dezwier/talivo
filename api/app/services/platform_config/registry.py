"""Talivo's admin settings: keys, types and defaults, as lfd-config Settings
(learnfromdata shared/config/SPEC.md). Validation and display live in service.py."""
from __future__ import annotations

from enum import Enum
from typing import Any, Callable

from lfd_config import Setting, min_app_version

from app.core.config import settings
from app.services.platform_config.exercise_defaults import default_exercise_flows


class PlatformConfigKey(str, Enum):
    DAILY_LIMIT_FREE = "daily_limit_free"
    DAILY_LIMIT_SUBSCRIBER = "daily_limit_subscriber"
    WEEKLY_EXPORT_LIMIT_FREE = "weekly_export_limit_free"
    TOPIC_ISLANDS_LIMIT_FREE = "topic_islands_limit_free"
    AI_IMAGE_CAPTION_LIMIT_FREE = "ai_image_caption_limit_free"
    AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER = "ai_image_caption_limit_subscriber"
    FREE_VOCAB_PACKS = "free_vocab_packs"
    FREE_THEORY_LEVELS = "free_theory_levels"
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
    MIN_APP_VERSION = "min_app_version"
    AI_TEXT_MODELS = "ai_text_models"
    AI_IMAGE_MODELS = "ai_image_models"


def _ai_models(kind: str) -> list[str]:
    from app.services.ai_model_service import default_image_models, default_text_models

    return default_image_models() if kind == "image" else default_text_models()


def _settings_default(getter: Callable[[], Any]) -> Callable[[], Any]:
    return getter


_ENTRIES: dict[PlatformConfigKey, Setting] = {
    PlatformConfigKey.DAILY_LIMIT_FREE: Setting(
        key=PlatformConfigKey.DAILY_LIMIT_FREE.value,
        label="Daily generation limit (free)",
        description="Max AI generations per day for free users: new card setup, lemma regen, or grammar breakdown each cost 1.",
        type="int",
        group="Quotas",
        default=_settings_default(lambda: settings.daily_limit_free),
        min=0,
        max=10_000,
    ),
    PlatformConfigKey.DAILY_LIMIT_SUBSCRIBER: Setting(
        key=PlatformConfigKey.DAILY_LIMIT_SUBSCRIBER.value,
        label="Daily generation limit (subscriber)",
        description="Max AI generations per day for subscribers: card setup, lemma regen, or grammar breakdown each cost 1.",
        type="int",
        group="Quotas",
        default=_settings_default(lambda: settings.daily_limit_subscriber),
        min=0,
        max=10_000,
    ),
    PlatformConfigKey.WEEKLY_EXPORT_LIMIT_FREE: Setting(
        key=PlatformConfigKey.WEEKLY_EXPORT_LIMIT_FREE.value,
        label="Weekly export limit (free)",
        description="Flashcard exports per week for free users.",
        type="int",
        group="Quotas",
        default=_settings_default(lambda: settings.weekly_export_limit_free),
        min=0,
        max=10_000,
    ),
    PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE: Setting(
        key=PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE.value,
        label="Topic islands limit (free)",
        description="Max owned topic decks for free users.",
        type="int",
        group="Quotas",
        default=_settings_default(lambda: settings.topic_islands_limit_free),
        min=0,
        max=10_000,
    ),
    PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_FREE: Setting(
        key=PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_FREE.value,
        label="AI image/caption limit (free)",
        description="AI image/caption generations per day for free users.",
        type="int",
        group="Quotas",
        default=_settings_default(lambda: settings.ai_image_caption_limit_free),
        min=0,
        max=10_000,
    ),
    PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER: Setting(
        key=PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER.value,
        label="AI image/caption limit (subscriber)",
        description="AI image/caption generations per day for subscribers.",
        type="int",
        group="Quotas",
        default=_settings_default(lambda: settings.ai_image_caption_limit_subscriber),
        min=0,
        max=10_000,
    ),
    PlatformConfigKey.FREE_VOCAB_PACKS: Setting(
        key=PlatformConfigKey.FREE_VOCAB_PACKS.value,
        label="Free vocab packs",
        description=(
            "Packs free users can follow and learn, comma-separated (A1.1, A1.2). "
            "Every other pack needs Premium; free users can only preview its cards."
        ),
        type="str",
        group="Quotas",
        default=_settings_default(lambda: settings.free_vocab_packs),
    ),
    PlatformConfigKey.FREE_THEORY_LEVELS: Setting(
        key=PlatformConfigKey.FREE_THEORY_LEVELS.value,
        label="Free theory levels",
        description=(
            "Course levels free users can learn, comma-separated (A1, A2). New theory cards of "
            "every other level need Premium; cards already learned stay in the reviews."
        ),
        type="str",
        group="Quotas",
        default=_settings_default(lambda: settings.free_theory_levels),
    ),
    PlatformConfigKey.CARDS_DUE_NOTIFY_THRESHOLD: Setting(
        key=PlatformConfigKey.CARDS_DUE_NOTIFY_THRESHOLD.value,
        label="Cards due notify threshold",
        description="Minimum due card count before cards-due notifications fire.",
        type="int",
        group="Notifications",
        default=lambda: 10,
        min=1,
        max=10_000,
    ),
    PlatformConfigKey.EXERCISE_FLOWS: Setting(
        key=PlatformConfigKey.EXERCISE_FLOWS.value,
        label="Exercise flows",
        description="Lesson exercise sequences per flow (new, learned, practice_swipe, drawer_single).",
        type="json",
        group="Exercise flows",
        default=default_exercise_flows,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_1_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_1_HOURS.value,
        label="Review delay bin 1 (hours)",
        description="Hours until next review after completing bin 1.",
        type="int",
        group="Leitner SRS",
        default=lambda: 3,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_2_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_2_HOURS.value,
        label="Review delay bin 2 (hours)",
        description="Hours until next review after completing bin 2.",
        type="int",
        group="Leitner SRS",
        default=lambda: 12,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_3_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_3_HOURS.value,
        label="Review delay bin 3 (hours)",
        description="Hours until next review after completing bin 3.",
        type="int",
        group="Leitner SRS",
        default=lambda: 24,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_4_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_4_HOURS.value,
        label="Review delay bin 4 (hours)",
        description="Hours until next review after completing bin 4.",
        type="int",
        group="Leitner SRS",
        default=lambda: 48,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_5_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_5_HOURS.value,
        label="Review delay bin 5 (hours)",
        description="Hours until next review after completing bin 5.",
        type="int",
        group="Leitner SRS",
        default=lambda: 96,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_6_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_6_HOURS.value,
        label="Review delay bin 6 (hours)",
        description="Hours until next review after completing bin 6.",
        type="int",
        group="Leitner SRS",
        default=lambda: 168,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS.value,
        label="Review delay bin 7 (hours)",
        description="Hours until next review after completing bin 7.",
        type="int",
        group="Leitner SRS",
        default=lambda: 336,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS: Setting(
        key=PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS.value,
        label="Review delay bin 8 (hours)",
        description=(
            "Hours until next review after completing bin 8. Bins 9+ add the "
            "gap between bin 7 and bin 8 for each step."
        ),
        type="int",
        group="Leitner SRS",
        default=lambda: 672,
        min=1,
        max=24 * 365,
    ),
    PlatformConfigKey.LEITNER_GRADUATION_BIN: Setting(
        key=PlatformConfigKey.LEITNER_GRADUATION_BIN.value,
        label="Graduation bin",
        description="Cards graduate when they reach this Leitner bin or higher.",
        type="int",
        group="Leitner SRS",
        default=lambda: 8,
        min=1,
        max=100,
    ),
    PlatformConfigKey.ENABLED_LANGUAGE_CODES: Setting(
        key=PlatformConfigKey.ENABLED_LANGUAGE_CODES.value,
        label="Enabled teaching languages",
        description=(
            "Native and learning language options shown in the app. "
            "When unset, all languages in the catalog are enabled."
        ),
        type="json",
        group="Languages",
        default=lambda: None,
    ),
    PlatformConfigKey.MIN_APP_VERSION: min_app_version(default="1.3.0"),
    PlatformConfigKey.AI_TEXT_MODELS: Setting(
        key=PlatformConfigKey.AI_TEXT_MODELS.value,
        label="Text models (newest first)",
        description=(
            "Models whose stored text (lemmas, grammar breakdowns, ...) users see, newest "
            "first: everyone sees the first one that has a version; a model left out is "
            "hidden. Users have no pick of their own. New text is made with OPENAI_MODEL."
        ),
        type="json",
        group="AI models",
        default=lambda: _ai_models("text"),
    ),
    PlatformConfigKey.AI_IMAGE_MODELS: Setting(
        key=PlatformConfigKey.AI_IMAGE_MODELS.value,
        label="Image models (newest first)",
        description=(
            "Models whose concept images users can see, newest first; as for text models. "
            "New images are made with OPENAI_IMAGE_MODEL."
        ),
        type="json",
        group="AI models",
        default=lambda: _ai_models("image"),
    ),
}


# The admin's Config page shows the groups in this order.
GROUP_ORDER = ["App", "Languages", "AI models", "Quotas", "Notifications", "Leitner SRS", "Exercise flows", "Crons"]

REGISTRY: dict[PlatformConfigKey, Setting] = dict(
    sorted(_ENTRIES.items(), key=lambda item: GROUP_ORDER.index(item[1].group))
)


def meta_for_key(key: str) -> Setting:
    try:
        enum_key = PlatformConfigKey(key)
    except ValueError as exc:
        raise KeyError(f"Unknown platform config key: {key}") from exc
    return REGISTRY[enum_key]
