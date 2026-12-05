"""
Tiny shared response models for endpoints that historically returned
single-key dicts.

These exist so the OpenAPI schema is accurate (the auto-generated client +
admin web tooling can read field types) and so endpoint signatures self-
document the JSON contract.
"""
from __future__ import annotations


from pydantic import BaseModel


class OkResponse(BaseModel):
    """``{"ok": true}`` style ack used by mutation endpoints with no payload."""

    ok: bool = True


class ExistsResponse(BaseModel):
    """``{"exists": true|false}`` for "does X exist?" endpoints."""

    exists: bool


class AvailabilityResponse(BaseModel):
    """``{"available": true|false}`` for "can I claim this username?" style checks."""

    available: bool
