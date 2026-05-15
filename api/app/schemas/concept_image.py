"""Schemas for concept-image API."""
from pydantic import BaseModel, Field

from app.core.config import settings


class AiImageCaptionDailyQuotaResponse(BaseModel):
    """Daily AI image/caption quota (generations per day, user timezone)."""

    used_today: int = Field(..., description="AI generations used today")
    limit: int = Field(
        ...,
        description=(
            f"Daily limit ({settings.ai_image_caption_limit_free} free, "
            f"{settings.ai_image_caption_limit_subscriber} subscriber)"
        ),
    )
    remaining_today: int = Field(..., description="Remaining generations allowed today")
    is_subscriber: bool = Field(..., description="Whether the user is a subscriber")
