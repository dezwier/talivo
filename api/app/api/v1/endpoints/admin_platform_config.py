"""Admin platform configuration endpoints."""
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_admin_user
from app.models.models import User
from app.schemas.platform_config import (
    PlatformConfigListResponse,
    PlatformConfigPatchRequest,
    PlatformConfigPatchResponse,
)
from app.services.platform_config import apply_patch, list_for_admin
from app.services.platform_config.registry import meta_for_key

router = APIRouter(prefix="/admin/platform-config", tags=["admin"])


@router.get("", response_model=PlatformConfigListResponse)
async def get_platform_config(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """List all platform config keys with defaults and effective values."""
    items = list_for_admin(session)
    return PlatformConfigListResponse(items=items)


@router.patch("", response_model=PlatformConfigPatchResponse)
async def patch_platform_config(
    body: PlatformConfigPatchRequest,
    current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Update platform config overrides. Pass null to revert a key to its default."""
    if not body.updates:
        items = list_for_admin(session)
        return PlatformConfigPatchResponse(items=items)

    for key in body.updates:
        try:
            meta_for_key(key)
        except KeyError:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Unknown platform config key: {key}",
            ) from None

    try:
        items = apply_patch(
            session,
            body.updates,
            admin_user_id=current_user.id,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    return PlatformConfigPatchResponse(items=items)
