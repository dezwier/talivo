"""
Tiny shared response models for endpoints that historically returned
single-key dicts.

These exist so the OpenAPI schema is accurate (the auto-generated client +
admin web tooling can read field types) and so endpoint signatures self-
document the JSON contract.
"""
from __future__ import annotations

from typing import Optional

from pydantic import BaseModel, Field


class OkResponse(BaseModel):
    """``{"ok": true}`` style ack used by mutation endpoints with no payload."""

    ok: bool = True


class ExistsResponse(BaseModel):
    """``{"exists": true|false}`` for "does X exist?" endpoints."""

    exists: bool


class AvailabilityResponse(BaseModel):
    """``{"available": true|false}`` for "can I claim this username?" style checks."""

    available: bool


class MessageResponse(BaseModel):
    """``{"message": "...", "ok": true}`` for human-friendly success acks.

    ``ok`` is preserved on all paths so older clients that branch on it keep
    working; new clients can rely on the message instead.
    """

    message: str = Field(..., description="Human-readable status message.")
    ok: bool = True
    detail: Optional[str] = Field(
        default=None,
        description="Optional secondary detail (e.g. instructions to the user).",
    )


class LinkedAccountsResponse(BaseModel):
    """``{"providers": [...]}`` returned by ``GET /auth/linked-accounts``."""

    providers: list[str] = Field(default_factory=list)


class LinkedAccountsMessageResponse(BaseModel):
    """``{"message": "...", "providers": [...]}`` for link/unlink endpoints.

    Distinct from :class:`MessageResponse` because these endpoints also return
    the post-mutation provider list so clients do not have to re-fetch.
    """

    message: str
    providers: list[str] = Field(default_factory=list)
