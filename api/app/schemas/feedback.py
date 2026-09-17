"""Schemas for public feedback submission."""
from pydantic import BaseModel, EmailStr, Field


class FeedbackSubmitRequest(BaseModel):
    """Public payload accepted from the studio contact forms."""

    email: EmailStr
    message: str = Field(..., min_length=1, max_length=4000)
    app_version: str | None = Field(default=None, max_length=40)
    source: str | None = Field(default="talivo.org", max_length=80)
    honeypot: str | None = Field(
        default=None,
        max_length=200,
        description="Bot trap field; real users should leave it empty.",
    )


class FeedbackSubmitResponse(BaseModel):
    """Generic response for feedback submission."""

    ok: bool = True
