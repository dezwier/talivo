"""Schemas for content reports."""
from pydantic import BaseModel, Field


class ContentReportCreatedResponse(BaseModel):
    id: int = Field(..., description="New content report id")
