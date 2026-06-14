"""Pydantic validation for platform config values."""
from __future__ import annotations

import re
from typing import Any, Optional

from pydantic import BaseModel, Field, field_validator, model_validator
from sqlmodel import Session

from app.models.enums import ExerciseType
from app.services.language_availability_service import (
    MIN_ENABLED_LANGUAGE_CODES,
    validate_enabled_language_codes,
)
from app.services.platform_config.exercise_defaults import EXERCISE_FLOW_NAMES
from app.services.platform_config.registry import PlatformConfigKey, meta_for_key

_GEMINI_MODEL_RE = re.compile(r"^gemini-[a-z0-9][a-z0-9._-]*$", re.IGNORECASE)
_IMAGEN_MODEL_RE = re.compile(r"^imagen-[a-z0-9][a-z0-9._-]*$", re.IGNORECASE)

_EMPTY_INHERIT_GEMINI_MODEL_KEYS = frozenset(
    {
        PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL,
        PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL,
        PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL,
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


class EnabledLanguageCodesConfig(BaseModel):
    codes: list[str] = Field(..., min_length=MIN_ENABLED_LANGUAGE_CODES)

    @field_validator("codes")
    @classmethod
    def validate_codes(cls, v: list[str]) -> list[str]:
        if len(v) < MIN_ENABLED_LANGUAGE_CODES:
            raise ValueError(
                f"enabled_language_codes must include at least {MIN_ENABLED_LANGUAGE_CODES} languages"
            )
        return v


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
            if not _GEMINI_MODEL_RE.match(s):
                raise ValueError("gemini_model must match gemini-* pattern")
        elif enum_key in _EMPTY_INHERIT_GEMINI_MODEL_KEYS:
            if s and not _GEMINI_MODEL_RE.match(s):
                raise ValueError(f"{key} must match gemini-* pattern or be empty")
        elif enum_key == PlatformConfigKey.GEMINI_IMAGE_MODEL:
            if not s:
                raise ValueError("gemini_image_model must not be empty")
            if not _IMAGEN_MODEL_RE.match(s):
                raise ValueError("gemini_image_model must match imagen-* pattern")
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
