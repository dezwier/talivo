"""Auth profile/preferences endpoints."""

from datetime import datetime

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from sqlalchemy import func
from sqlmodel import Session, select

from app.api.v1.endpoints.auth_shared import user_to_response
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Language, User, UserAuthIdentity, UserDeviceToken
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
from app.services.firebase_auth import update_firebase_user_email
from app.services.image_service import delete_user_image_file, process_user_profile_image, save_user_image
from app.services.language_availability_service import assert_language_enabled
from app.services.user_service import delete_all_user_data_keep_account, delete_user_account, delete_user_data

router = APIRouter(prefix="/auth", tags=["auth"])


@router.patch("/update-languages", response_model=AuthResponse)
async def update_user_languages(
    update_data: UpdateUserLanguagesRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's native and/or learning language."""
    user = current_user
    if update_data.lang_native is not None:
        try:
            normalized = assert_language_enabled(
                session, update_data.lang_native, field="lang_native"
            )
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc
        language = session.exec(select(Language).where(Language.code == normalized)).first()
        if not language:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid language code: {normalized}",
            )
        user.lang_native = normalized

    if update_data.lang_learning is not None:
        if update_data.lang_learning:
            try:
                normalized = assert_language_enabled(
                    session, update_data.lang_learning, field="lang_learning"
                )
            except ValueError as exc:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=str(exc),
                ) from exc
            language = session.exec(select(Language).where(Language.code == normalized)).first()
            if not language:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Invalid language code: {normalized}",
                )
            user.lang_learning = normalized
        else:
            user.lang_learning = ""

    session.add(user)
    session.commit()
    session.refresh(user)
    return AuthResponse(
        user=user_to_response(session, user),
        access_token="",
        message="Languages updated successfully",
    )


@router.patch("/update-leitner-config", response_model=AuthResponse)
async def update_leitner_config(
    update_data: UpdateLeitnerConfigRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's legacy Leitner interval-start preference."""
    user = current_user
    if update_data.leitner_interval_start is not None:
        if update_data.leitner_interval_start < 1 or update_data.leitner_interval_start > 24:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="leitner_interval_start must be between 1 and 24",
            )
        user.leitner_interval_start = update_data.leitner_interval_start

    session.add(user)
    session.commit()
    session.refresh(user)
    return AuthResponse(
        user=user_to_response(session, user),
        access_token="",
        message="Leitner configuration updated successfully",
    )


@router.post("/upload-profile-image", response_model=AuthResponse)
async def upload_profile_image(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Upload a profile image for a user."""
    user = current_user
    try:
        file_content = await file.read()
        image_bytes = process_user_profile_image(file_content)
        save_user_image(user.username, image_bytes)
        image_url = f"/assets/users/{user.username}.jpg"
        if user.image_url and user.image_url != image_url:
            delete_user_image_file(user.image_url)
        user.image_url = image_url
        session.add(user)
        session.commit()
        session.refresh(user)
        return AuthResponse(
            user=user_to_response(session, user),
            access_token="",
            message="Profile image uploaded successfully",
        )
    except HTTPException:
        raise
    except Exception as error:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to upload profile image: {str(error)}",
        ) from error


@router.patch("/update-daily-goal", response_model=AuthResponse)
async def update_daily_goal(
    update_data: UpdateDailyGoalRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's daily training goal."""
    allowed_values = list(range(5, 61, 5))
    if update_data.daily_goal not in allowed_values:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"daily_goal must be one of: {allowed_values}",
        )
    current_user.daily_goal = update_data.daily_goal
    session.add(current_user)
    session.commit()
    session.refresh(current_user)
    return AuthResponse(
        user=user_to_response(session, current_user),
        access_token="",
        message="Daily goal updated successfully",
    )


@router.get("/check-username", response_model=AvailabilityResponse)
async def check_username(
    username: str = Query(..., min_length=3, max_length=50, description="Username to check"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Check if a username is available (excluding current user's username)."""
    if username == current_user.username:
        return AvailabilityResponse(available=True)
    existing_user = session.exec(select(User).where(User.username == username)).first()
    return AvailabilityResponse(available=existing_user is None)


@router.patch("/update-profile", response_model=AuthResponse)
async def update_profile(
    update_data: UpdateProfileRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update user's profile information (username, email, password, full_name)."""
    user = current_user
    if update_data.password is not None:
        if user.password is not None:
            if not update_data.current_password:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Current password is required when updating password",
                )
            if not user.verify_password(update_data.current_password):
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Current password is incorrect",
                )
        user.password = User.hash_password(update_data.password)
        existing_pw_identity = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == user.id,
                UserAuthIdentity.provider == "password",
            )
        ).first()
        if not existing_pw_identity:
            session.add(
                UserAuthIdentity(
                    user_id=user.id,
                    provider="password",
                    provider_user_id=str(user.id),
                )
            )

    if update_data.username is not None and update_data.username != user.username:
        existing_user = session.exec(select(User).where(User.username == update_data.username)).first()
        if existing_user:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Username already exists")
        user.username = update_data.username

    if update_data.email is not None and update_data.email.lower() != user.email.lower():
        email_normalized = str(update_data.email).strip().lower()
        existing_email = session.exec(
            select(User).where(func.lower(User.email) == email_normalized)
        ).first()
        if existing_email:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Email already exists")
        # Keep Firebase Auth in sync so the old mailbox cannot reset the password
        # for this UID, and so the newly displayed email can actually sign in.
        if user.firebase_uid:
            try:
                update_firebase_user_email(user.firebase_uid, email_normalized)
            except ValueError as exc:
                detail = str(exc)
                if "already exists" in detail.lower():
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="Email already exists",
                    ) from exc
                raise HTTPException(
                    status_code=status.HTTP_502_BAD_GATEWAY,
                    detail="Could not update authentication email",
                ) from exc
        user.email = email_normalized
        firebase_identity = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == user.id,
                UserAuthIdentity.provider == "firebase",
            )
        ).first()
        if firebase_identity is not None:
            firebase_identity.email = email_normalized
            session.add(firebase_identity)

    if update_data.full_name is not None:
        user.full_name = update_data.full_name

    if update_data.timezone is not None:
        timezone_value = update_data.timezone.strip() if update_data.timezone.strip() else None
        if timezone_value:
            if timezone_value.startswith("offset:"):
                try:
                    offset_minutes = int(timezone_value.split(":", 1)[1])
                    if not -720 <= offset_minutes <= 720:
                        raise ValueError("Offset out of range")
                    user.timezone = timezone_value
                except (ValueError, IndexError):
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail='Invalid timezone. Use IANA (e.g. Europe/Brussels) or "offset:MINUTES".',
                    ) from None
            else:
                try:
                    from zoneinfo import ZoneInfo

                    ZoneInfo(timezone_value)
                    user.timezone = timezone_value
                except Exception:
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="Invalid timezone. Use IANA name (e.g. Europe/Brussels).",
                    ) from None
        else:
            user.timezone = None

    session.add(user)
    session.commit()
    session.refresh(user)
    return AuthResponse(
        user=user_to_response(session, user),
        access_token="",
        message="Profile updated successfully",
    )


@router.get("/push-preferences", response_model=PushPreferencesResponse)
async def get_push_preferences(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get current user's push notification preferences."""
    session.refresh(current_user)
    return PushPreferencesResponse(
        push_card_creation_enabled=current_user.push_card_creation_enabled,
        push_cards_due_enabled=current_user.push_cards_due_enabled,
        push_daily_reminder_enabled=current_user.push_daily_reminder_enabled,
        push_trophy_enabled=current_user.push_trophy_enabled,
        push_sharing_enabled=current_user.push_sharing_enabled,
        push_friend_requests_enabled=getattr(current_user, "push_friend_requests_enabled", True),
        daily_reminder_minutes=current_user.daily_reminder_minutes,
    )


@router.patch("/push-preferences", response_model=AuthResponse)
async def update_push_preferences(
    update_data: UpdatePushPreferencesRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update current user's push notification preferences."""
    user = current_user
    if update_data.push_card_creation_enabled is not None:
        user.push_card_creation_enabled = update_data.push_card_creation_enabled
    if update_data.push_cards_due_enabled is not None:
        user.push_cards_due_enabled = update_data.push_cards_due_enabled
    if update_data.push_daily_reminder_enabled is not None:
        user.push_daily_reminder_enabled = update_data.push_daily_reminder_enabled
    if update_data.push_trophy_enabled is not None:
        user.push_trophy_enabled = update_data.push_trophy_enabled
    if update_data.push_sharing_enabled is not None:
        user.push_sharing_enabled = update_data.push_sharing_enabled
    if update_data.push_friend_requests_enabled is not None:
        user.push_friend_requests_enabled = update_data.push_friend_requests_enabled
    if update_data.daily_reminder_minutes is not None:
        user.daily_reminder_minutes = update_data.daily_reminder_minutes
    session.add(user)
    session.commit()
    session.refresh(user)
    return AuthResponse(
        user=user_to_response(session, user),
        access_token="",
        message="Push preferences updated",
    )


@router.post("/device-token", status_code=status.HTTP_204_NO_CONTENT)
async def register_device_token(
    body: RegisterDeviceTokenRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Register or refresh device token for push notifications."""
    now = datetime.utcnow()
    existing = session.exec(
        select(UserDeviceToken).where(UserDeviceToken.token == body.token)
    ).first()
    if existing:
        if existing.user_id != current_user.id:
            existing.user_id = current_user.id
            existing.last_used_at = now
            session.add(existing)
        else:
            existing.last_used_at = now
            existing.platform = body.platform
            session.add(existing)
    else:
        session.add(
            UserDeviceToken(
                user_id=current_user.id,
                token=body.token,
                platform=body.platform,
                last_used_at=now,
            )
        )
    session.commit()
    return None


@router.delete("/delete-user-data")
async def delete_user_data_endpoint(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete exercises, user_lemma_script rows, and lessons for a user."""
    try:
        result = delete_user_data(session, current_user.id)
        return {
            "success": True,
            "message": "User data deleted successfully",
            "exercises_deleted": result["exercises_deleted"],
            "user_lemma_scripts_deleted": result["user_lemma_scripts_deleted"],
            "user_lemmas_deleted": result["user_lemma_scripts_deleted"],
            "lessons_deleted": result["lessons_deleted"],
        }
    except ValueError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    except Exception as error:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete user data: {str(error)}",
        ) from error


@router.delete("/all-data", status_code=status.HTTP_204_NO_CONTENT)
async def delete_all_data_keep_account(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete all data tied to current user while keeping account."""
    try:
        delete_all_user_data_keep_account(session, current_user.id)
        return None
    except ValueError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    except Exception as error:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete all data: {str(error)}",
        ) from error


@router.delete("/account", status_code=status.HTTP_204_NO_CONTENT)
async def delete_account(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Permanently delete current user's account and owned data."""
    try:
        delete_user_account(session, current_user.id)
        return None
    except ValueError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    except Exception as error:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete account: {str(error)}",
        ) from error
