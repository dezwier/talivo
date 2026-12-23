"""Public tier limits for client display (marketing, premium comparison)."""
from typing import List, Optional

from pydantic import BaseModel, Field


class TierLimits(BaseModel):
    daily_limit_concepts: int = Field(..., ge=0)
    weekly_export_limit: Optional[int] = Field(
        None, ge=0, description="Null means unlimited (subscribers)"
    )
    topic_islands_limit: Optional[int] = Field(
        None, ge=0, description="Null means unlimited (subscribers)"
    )
    ai_image_caption_limit: int = Field(..., ge=0)


class PublicLimitsResponse(BaseModel):
    free: TierLimits
    subscriber: TierLimits
    free_vocab_packs: List[str] = Field(
        default_factory=list, description="Packs free users can learn (A1.1); premium has all"
    )
    free_theory_levels: List[str] = Field(
        default_factory=list, description="Course levels free users can learn (A1); premium has all"
    )
