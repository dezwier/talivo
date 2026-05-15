"""
AI image/caption usage log for daily quota. One row per AI generation request.
"""
from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class AiImageCaptionUsageLog(SQLModel, table=True):
    """Log of AI image/caption requests for daily quota."""

    __tablename__ = "ai_image_caption_usage_log"  # type: ignore[assignment]

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(..., foreign_key="user.id")
    created_at: datetime = Field(...)
