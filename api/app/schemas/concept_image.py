"""Schemas for concept-image API."""
from pydantic import BaseModel, Field


class AiImageCaptionDailyQuotaResponse(BaseModel):
    """Daily AI image/caption quota (generations per day, user timezone)."""

    used_today: int = Field(..., description="AI generations used today")
    limit: int = Field(
        ...,
        description="Daily AI image/caption limit for the user's tier",
    )
    remaining_today: int = Field(..., description="Remaining generations allowed today")
    is_subscriber: bool = Field(..., description="Whether the user is a subscriber")
