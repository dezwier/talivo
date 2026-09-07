"""Auth profile/preferences endpoints."""

from fastapi import APIRouter, Depends, File, Query, UploadFile, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.auth import (
    AuthResponse,
    PushPreferencesResponse,
    RegisterDeviceTokenRequest,
    UpdateDailyGoalRequest,
    UpdateLeitnerConfigRequest,
    UpdateProfileRequest,
    UpdatePushPreferencesRequest,
    UpdateUserLanguagesRequest,
)
from app.schemas.common import AvailabilityResponse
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


@router.post("/upload-profile-image", response_model=AuthResponse)
async def upload_profile_image(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Upload a profile image for a user."""
    file_content = await file.read()
    return profile.apply_profile_image(session, current_user, file_content)


@router.patch("/update-daily-goal", response_model=AuthResponse)
async def update_daily_goal(
    update_data: UpdateDailyGoalRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's daily training goal."""
    return profile.update_daily_goal(session, current_user, update_data)


@router.get("/check-username", response_model=AvailabilityResponse)
async def check_username(
    username: str = Query(..., min_length=3, max_length=50, description="Username to check"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Check if a username is available (excluding current user's username)."""
    return profile.check_username_available(session, current_user, username)


@router.patch("/update-profile", response_model=AuthResponse)
def update_profile(
    update_data: UpdateProfileRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's profile information (username, email, password, full_name)."""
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


@router.post("/device-token", status_code=status.HTTP_204_NO_CONTENT)
def register_device_token(
    body: RegisterDeviceTokenRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Register or refresh device token for push notifications."""
    profile.register_device_token(session, current_user, body)
    return None


@router.delete("/delete-user-data")
async def delete_user_data_endpoint(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete exercises, user_lemma_script rows, and lessons for a user."""
    return profile.delete_learning_data(session, current_user.id)


@router.delete("/all-data", status_code=status.HTTP_204_NO_CONTENT)
async def delete_all_data_keep_account(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete all data tied to current user while keeping account."""
    profile.delete_all_data_keep_account(session, current_user.id)
    return None


@router.delete("/account", status_code=status.HTTP_204_NO_CONTENT)
async def delete_account(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Permanently delete current user's account and owned data."""
    profile.delete_account(session, current_user.id)
    return None
