"""Pydantic validation for platform config values."""
from __future__ import annotations

import re
from typing import Any, Optional

from croniter import croniter
from pydantic import BaseModel, Field, field_validator, model_validator
from sqlmodel import Session

from app.models.enums import ExerciseType
from app.services.language_availability_service import validate_enabled_language_codes
from app.services.platform_config.exercise_defaults import EXERCISE_FLOW_NAMES
from app.services.platform_config.progress_defaults import CEFR_BANDS
from app.services.platform_config.registry import PlatformConfigKey, meta_for_key

_GEMINI_MODEL_RE = re.compile(r"^gemini-[a-z0-9][a-z0-9._-]*$", re.IGNORECASE)
_IMAGEN_MODEL_RE = re.compile(r"^imagen-[a-z0-9][a-z0-9._-]*$", re.IGNORECASE)
# Native Gemini image models include "image" in the id (e.g. gemini-3.1-flash-image).
_GEMINI_IMAGE_MODEL_RE = re.compile(
    r"^gemini-[a-z0-9][a-z0-9._-]*image[a-z0-9._-]*$",
    re.IGNORECASE,
)
_APP_VERSION_RE = re.compile(r"^\d+\.\d+(\.\d+)*$")
_APP_VERSION_KEYS = frozenset(
    {
        PlatformConfigKey.MIN_APP_VERSION,
        PlatformConfigKey.LATEST_APP_VERSION,
    }
)
DEFAULT_GEMINI_MODEL = "gemini-3-flash-preview"


def is_valid_gemini_model_id(value: str) -> bool:
    return bool(_GEMINI_MODEL_RE.match((value or "").strip()))


def is_valid_gemini_image_model_id(value: str) -> bool:
    s = (value or "").strip()
    return bool(_GEMINI_IMAGE_MODEL_RE.match(s) or _IMAGEN_MODEL_RE.match(s))

_EMPTY_INHERIT_GEMINI_MODEL_KEYS = frozenset(
    {
        PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL,
        PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL,
        PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL,
        PlatformConfigKey.GEMINI_CONVERSATION_MODEL,
        PlatformConfigKey.GEMINI_CONVERSATION_STT_MODEL,
    }
)
_VALID_EXERCISE_TYPES = {e.value for e in ExerciseType}


class ExerciseStepParameters(BaseModel):
    blankPercentage: Optional[float] = Field(None, ge=0.0, le=1.0)


class ExerciseStepConfig(BaseModel):
    types: list[str] = Field(..., min_length=1)
    per_concept: bool
    parameters: Optional[ExerciseStepParameters] = None

    @field_validator("types")
    @classmethod
    def validate_types(cls, v: list[str]) -> list[str]:
        for t in v:
            if t not in _VALID_EXERCISE_TYPES:
                raise ValueError(f"Invalid exercise type: {t}")
        return v


class ExerciseFlowsConfig(BaseModel):
    new: list[ExerciseStepConfig] = Field(..., min_length=1)
    learned: list[ExerciseStepConfig] = Field(..., min_length=1)
    practice_swipe: list[ExerciseStepConfig] = Field(..., min_length=1)
    drawer_single: list[ExerciseStepConfig] = Field(..., min_length=1)

    @model_validator(mode="before")
    @classmethod
    def require_all_flow_keys(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data
        missing = [f for f in EXERCISE_FLOW_NAMES if f not in data]
        if missing:
            raise ValueError(f"Missing exercise flow keys: {', '.join(missing)}")
        return data


class VocabularyXpRewardsConfig(BaseModel):
    learn_word_card: int = Field(..., ge=0)
    word_bin_advance: int = Field(..., ge=0)
    graduate_word: int = Field(..., ge=0)
    learn_sentence_card: int = Field(..., ge=0)
    sentence_bin_advance: int = Field(..., ge=0)
    graduate_sentence: int = Field(..., ge=0)


class LinguisticsXpRewardsConfig(BaseModel):
    complete_lesson: int = Field(..., ge=0)
    standalone_exercise_success: int = Field(..., ge=0)


class TalksXpRewardsConfig(BaseModel):
    word_sent: int = Field(..., ge=0)


class XpRewardsConfig(BaseModel):
    vocabulary: VocabularyXpRewardsConfig
    linguistics: LinguisticsXpRewardsConfig
    talks: TalksXpRewardsConfig


class CefrBandMilestonesConfig(BaseModel):
    complete_all_words: bool
    complete_all_lessons: bool
    successful_exercises: int = Field(..., ge=0)
    talks_words: int = Field(..., ge=0)


class CefrMilestonesConfig(BaseModel):
    A1: CefrBandMilestonesConfig
    A2: CefrBandMilestonesConfig
    B1: CefrBandMilestonesConfig
    B2: CefrBandMilestonesConfig
    C1: CefrBandMilestonesConfig
    C2: CefrBandMilestonesConfig

    @model_validator(mode="before")
    @classmethod
    def require_all_bands(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data
        missing = [band for band in CEFR_BANDS if band not in data]
        if missing:
            raise ValueError(f"Missing CEFR milestone bands: {', '.join(missing)}")
        return data


class EnabledLanguageCodesConfig(BaseModel):
    codes: list[str] = Field(..., min_length=1)

    @field_validator("codes")
    @classmethod
    def validate_codes(cls, v: list[str]) -> list[str]:
        if not v:
            raise ValueError("enabled_language_codes must not be empty")
        return v


def validate_cron_jobs_config(value: Any) -> dict[str, dict[str, Any]]:
    """Validate admin cron_jobs overlay. Unknown ids rejected; missing ids keep YAML defaults."""
    from app.crons.config import yaml_jobs_as_config_dict

    if not isinstance(value, dict):
        raise ValueError("cron_jobs must be an object keyed by job id")
    defaults = yaml_jobs_as_config_dict()
    extra = sorted(set(value) - set(defaults))
    if extra:
        raise ValueError(f"Unknown cron job ids: {', '.join(extra)}")
    out: dict[str, dict[str, Any]] = {}
    for job_id, default_entry in defaults.items():
        raw = value.get(job_id, default_entry)
        if not isinstance(raw, dict):
            raise ValueError(f"cron_jobs.{job_id} must be an object")
        enabled = raw.get("enabled", default_entry["enabled"])
        if not isinstance(enabled, bool):
            raise ValueError(f"cron_jobs.{job_id}.enabled must be a boolean")
        schedule = raw.get("schedule", default_entry["schedule"])
        if not isinstance(schedule, str) or not schedule.strip():
            raise ValueError(f"cron_jobs.{job_id}.schedule must be a cron expression")
        schedule = schedule.strip()
        try:
            croniter(schedule)
        except (ValueError, KeyError) as exc:
            raise ValueError(
                f"cron_jobs.{job_id}.schedule is not a valid cron expression"
            ) from exc
        params = raw.get("params", default_entry.get("params") or {})
        if not isinstance(params, dict):
            raise ValueError(f"cron_jobs.{job_id}.params must be an object")
        out[job_id] = {
            "enabled": enabled,
            "schedule": schedule,
            "params": params,
        }
    return out


def validate_config_value(
    key: str,
    value: Any,
    *,
    session: Optional[Session] = None,
) -> Any:
    """Validate and normalize a value for the given config key. Raises ValueError."""
    meta = meta_for_key(key)
    enum_key = PlatformConfigKey(key)

    if value is None:
        return None

    if meta.value_type == "int":
        v = int(value)
        if meta.min_value is not None and v < meta.min_value:
            raise ValueError(f"{key} must be >= {meta.min_value}")
        if meta.max_value is not None and v > meta.max_value:
            raise ValueError(f"{key} must be <= {meta.max_value}")
        return v

    if meta.value_type == "float":
        v = float(value)
        if meta.min_value is not None and v < meta.min_value:
            raise ValueError(f"{key} must be >= {meta.min_value}")
        if meta.max_value is not None and v > meta.max_value:
            raise ValueError(f"{key} must be <= {meta.max_value}")
        return v

    if meta.value_type == "str":
        s = str(value).strip()
        if enum_key == PlatformConfigKey.GEMINI_MODEL:
            if not s:
                raise ValueError("gemini_model must not be empty")
            if not is_valid_gemini_model_id(s):
                raise ValueError("gemini_model must match gemini-* pattern")
        elif enum_key in _EMPTY_INHERIT_GEMINI_MODEL_KEYS:
            if s and not is_valid_gemini_model_id(s):
                raise ValueError(f"{key} must match gemini-* pattern or be empty")
        elif enum_key == PlatformConfigKey.GEMINI_IMAGE_MODEL:
            if not s:
                raise ValueError("gemini_image_model must not be empty")
            if not is_valid_gemini_image_model_id(s):
                raise ValueError(
                    "gemini_image_model must match gemini-*-image* or imagen-* pattern"
                )
        elif enum_key in _APP_VERSION_KEYS:
            if not s:
                raise ValueError(f"{key} must not be empty")
            if not _APP_VERSION_RE.match(s):
                raise ValueError(f"{key} must be a version like 1.3.0")
        return s

    if meta.value_type == "json":
        if enum_key == PlatformConfigKey.EXERCISE_FLOWS:
            parsed = ExerciseFlowsConfig.model_validate(value)
            return parsed.model_dump(mode="python")
        if enum_key == PlatformConfigKey.ENABLED_LANGUAGE_CODES:
            if not isinstance(value, list):
                raise ValueError("enabled_language_codes must be a list of language codes")
            EnabledLanguageCodesConfig.model_validate({"codes": value})
            if session is None:
                raise ValueError("session is required to validate enabled_language_codes")
            return validate_enabled_language_codes(session, value)
        if enum_key == PlatformConfigKey.CRON_JOBS:
            return validate_cron_jobs_config(value)
        if enum_key == PlatformConfigKey.XP_REWARDS:
            parsed = XpRewardsConfig.model_validate(value)
            return parsed.model_dump(mode="python")
        if enum_key == PlatformConfigKey.CEFR_MILESTONES:
            parsed = CefrMilestonesConfig.model_validate(value)
            return parsed.model_dump(mode="python")
        raise ValueError(f"Unsupported json key: {key}")

    raise ValueError(f"Unsupported value type: {meta.value_type}")


def exercise_flows_to_api_dict(flows: dict[str, list[dict[str, Any]]]) -> dict[str, list[dict[str, Any]]]:
    """Convert stored exercise flows to API-compatible dicts (parameters as dict or None)."""
    out: dict[str, list[dict[str, Any]]] = {}
    for flow_name, steps in flows.items():
        normalized: list[dict[str, Any]] = []
        for step in steps:
            params = step.get("parameters")
            if isinstance(params, dict):
                params_out = params or None
            else:
                params_out = None
            normalized.append(
                {
                    "types": list(step["types"]),
                    "per_concept": bool(step["per_concept"]),
                    "parameters": params_out,
                }
            )
        out[flow_name] = normalized
    return out
