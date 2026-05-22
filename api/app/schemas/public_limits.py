"""Public tier limits for client display (marketing, premium comparison)."""
from typing import Optional

from pydantic import BaseModel, Field


class TierLimits(BaseModel):
    daily_limit_concepts: int = Field(..., ge=0)
    weekly_export_limit: Optional[int] = Field(
        None, ge=0, description="Null means unlimited (subscribers)"
    )
    topic_islands_limit: Optional[int] = Field(
        None, ge=0, description="Null means unlimited (subscribers)"
    )
    grammar_breakdown_limit: int = Field(..., ge=0)
    ai_image_caption_limit: int = Field(..., ge=0)


class PublicLimitsResponse(BaseModel):
    free: TierLimits
    subscriber: TierLimits
