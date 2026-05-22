"""Platform configuration service (DB overrides + defaults)."""
from app.services.platform_config.registry import PlatformConfigKey
from app.services.platform_config.service import (
    apply_patch,
    get_cards_due_notify_threshold,
    get_exercise_config,
    get_exercise_flows,
    get_float,
    get_gemini_grammar_tag_model,
    get_gemini_grammar_tag_temperature,
    get_gemini_model,
    get_gemini_temperature,
    get_int,
    get_raw,
    get_str,
    list_for_admin,
    reset_cache_for_tests,
)

__all__ = [
    "PlatformConfigKey",
    "apply_patch",
    "get_cards_due_notify_threshold",
    "get_exercise_config",
    "get_exercise_flows",
    "get_float",
    "get_gemini_grammar_tag_model",
    "get_gemini_grammar_tag_temperature",
    "get_gemini_model",
    "get_gemini_temperature",
    "get_int",
    "get_raw",
    "get_str",
    "list_for_admin",
    "reset_cache_for_tests",
]
