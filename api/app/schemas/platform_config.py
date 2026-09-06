"""Admin platform configuration API schemas."""
from __future__ import annotations

from typing import Any, Literal, Optional

from pydantic import BaseModel, Field


class PlatformConfigItemResponse(BaseModel):
    key: str
    label: str
    description: str
    type: Literal["int", "float", "str", "json"]
    group: Literal[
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
    default: Any
    effective: Any
    resolved_effective: Optional[Any] = None
    source: Literal["default", "override"]
    min_value: Optional[float] = None
    max_value: Optional[float] = None
    updated_at: Optional[str] = None
    updated_by_username: Optional[str] = None


class PlatformConfigListResponse(BaseModel):
    items: list[PlatformConfigItemResponse]


class PlatformConfigPatchRequest(BaseModel):
    updates: dict[str, Any] = Field(
        ...,
        description="Partial updates; null value removes DB override for that key",
    )


class PlatformConfigPatchResponse(BaseModel):
    items: list[PlatformConfigItemResponse]
