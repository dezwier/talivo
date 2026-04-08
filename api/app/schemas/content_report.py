"""Schemas for content reports."""
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field


class ContentReportCreatedResponse(BaseModel):
    id: int = Field(..., description="New content report id")


class ContentReportMeResponse(BaseModel):
    """Current user's latest report for a concept (safe fields only; no internal asset paths)."""

    id: int
    status: str
    report_target_type: str = "card"
    reported_user_id: Optional[int] = None
    reason_code: str
    reason_text: Optional[str] = None
    created_at: datetime
    has_screenshot: bool = Field(
        ...,
        description="True if the user attached a screenshot when submitting.",
    )
