"""Pydantic validation for platform config values."""
from __future__ import annotations

from typing import Any, Optional

from pydantic import BaseModel, Field, field_validator, model_validator
from sqlmodel import Session

from app.models.enums import ExerciseType
from app.services.language_availability_service import validate_enabled_language_codes
from app.services.platform_config.exercise_defaults import EXERCISE_FLOW_NAMES
from app.services.platform_config.registry import PlatformConfigKey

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
    codes: list[str] = Field(..., min_length=1)

    @field_validator("codes")
    @classmethod
    def validate_codes(cls, v: list[str]) -> list[str]:
        if not v:
            raise ValueError("enabled_language_codes must not be empty")
        return v


def validate_config_value(
    key: str,
    value: Any,
    *,
    session: Optional[Session] = None,
) -> Any:
    """Talivo's own checks for its JSON settings (lfd-config checks types and bounds first).
    Returns the value to store; raises ValueError."""
    enum_key = PlatformConfigKey(key)
    if enum_key == PlatformConfigKey.EXERCISE_FLOWS:
        return ExerciseFlowsConfig.model_validate(value).model_dump(mode="python")
    if enum_key == PlatformConfigKey.ENABLED_LANGUAGE_CODES:
        if not isinstance(value, list):
            raise ValueError("enabled_language_codes must be a list of language codes")
        EnabledLanguageCodesConfig.model_validate({"codes": value})
        if session is None:
            raise ValueError("session is required to validate enabled_language_codes")
        return validate_enabled_language_codes(session, value)
    if enum_key in (PlatformConfigKey.AI_TEXT_MODELS, PlatformConfigKey.AI_IMAGE_MODELS):
        from app.services.ai_model_service import validate_model_list

        return validate_model_list(value)
    return value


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
