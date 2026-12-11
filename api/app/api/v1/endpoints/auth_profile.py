"""Auth profile/preferences endpoints."""

from fastapi import APIRouter, Depends
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.auth import (
    AuthResponse,
    AiModelsResponse,
    PushPreferencesResponse,
    UpdateDailyGoalRequest,
    UpdateLeitnerConfigRequest,
    UpdateProfileRequest,
    UpdateAiModelsRequest,
    UpdatePushPreferencesRequest,
    UpdateUserLanguagesRequest,
)
from app.services.auth_service import profile

router = APIRouter(prefix="/auth", tags=["auth"])


@router.patch("/update-languages", response_model=AuthResponse)
async def update_user_languages(
    update_data: UpdateUserLanguagesRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's native and/or learning language."""
    return profile.update_user_languages(session, current_user, update_data)


@router.patch("/update-leitner-config", response_model=AuthResponse)
async def update_leitner_config(
    update_data: UpdateLeitnerConfigRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's legacy Leitner interval-start preference."""
    return profile.update_leitner_config(session, current_user, update_data)


@router.patch("/update-daily-goal", response_model=AuthResponse)
async def update_daily_goal(
    update_data: UpdateDailyGoalRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's daily training goal."""
    return profile.update_daily_goal(session, current_user, update_data)


@router.patch("/update-profile", response_model=AuthResponse)
def update_profile(
    update_data: UpdateProfileRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update the user's username, full name, avatar and timezone."""
    return profile.update_profile(session, current_user, update_data)


@router.get("/push-preferences", response_model=PushPreferencesResponse)
async def get_push_preferences(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get current user's push notification preferences."""
    return profile.get_push_preferences(session, current_user)


@router.patch("/push-preferences", response_model=AuthResponse)
async def update_push_preferences(
    update_data: UpdatePushPreferencesRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update current user's push notification preferences."""
    return profile.update_push_preferences(session, current_user, update_data)


@router.get("/ai-models", response_model=AiModelsResponse)
async def get_ai_models(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """The user's text and image model picks ("newest" or a model) and the options."""
    return profile.get_ai_models(session, current_user)


@router.patch("/ai-models", response_model=AiModelsResponse)
async def update_ai_models(
    update_data: UpdateAiModelsRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Pick the text and image models whose content the user sees ("newest" follows the newest)."""
    return profile.update_ai_models(session, current_user, update_data)
