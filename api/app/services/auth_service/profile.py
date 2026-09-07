"""Profile, preference, and account-data operations behind the /auth endpoints."""

from datetime import datetime

from sqlalchemy import func
from sqlmodel import Session, select

from app.core.exceptions import (
    AuthenticationError,
    InfrastructureError,
    NotFoundError,
    ValidationError,
)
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
from app.services.auth_service.responses import user_to_response
from app.services.image_service.service import (
    delete_user_image_file,
    process_user_profile_image,
    save_user_image,
)
from app.services.language_availability_service import assert_language_enabled
from app.services.user_service import (
    delete_all_user_data_keep_account,
    delete_user_account,
    delete_user_data,
)

__all__ = [
    "apply_profile_image",
    "check_username_available",
    "delete_account",
    "delete_all_data_keep_account",
    "delete_learning_data",
    "get_push_preferences",
    "register_device_token",
    "update_daily_goal",
    "update_leitner_config",
    "update_profile",
    "update_push_preferences",
    "update_user_languages",
]

DAILY_GOAL_ALLOWED_VALUES = list(range(5, 61, 5))


def _save_and_respond(session: Session, user: User, message: str) -> AuthResponse:
    """Persist user edits and return the standard profile envelope.

    ``access_token`` is empty because these routes never re-issue a token.
    """
    session.add(user)
    session.commit()
    session.refresh(user)
    return AuthResponse(
        user=user_to_response(session, user),
        access_token="",
        message=message,
    )


def _normalized_language_code(session: Session, code: str, *, field: str) -> str:
    try:
        normalized = assert_language_enabled(session, code, field=field)
    except ValueError as exc:
        raise ValidationError(str(exc)) from exc
    language = session.exec(select(Language).where(Language.code == normalized)).first()
    if not language:
        raise ValidationError(f"Invalid language code: {normalized}")
    return normalized


def update_user_languages(
    session: Session, user: User, update_data: UpdateUserLanguagesRequest
) -> AuthResponse:
    """Update user's native and/or learning language."""
    if update_data.lang_native is not None:
        user.lang_native = _normalized_language_code(
            session, update_data.lang_native, field="lang_native"
        )

    if update_data.lang_learning is not None:
        if update_data.lang_learning:
            user.lang_learning = _normalized_language_code(
                session, update_data.lang_learning, field="lang_learning"
            )
        else:
            user.lang_learning = ""

    return _save_and_respond(session, user, "Languages updated successfully")


def update_leitner_config(
    session: Session, user: User, update_data: UpdateLeitnerConfigRequest
) -> AuthResponse:
    """Update user's legacy Leitner interval-start preference."""
    if update_data.leitner_interval_start is not None:
        if not 1 <= update_data.leitner_interval_start <= 24:
            raise ValidationError("leitner_interval_start must be between 1 and 24")
        user.leitner_interval_start = update_data.leitner_interval_start

    return _save_and_respond(session, user, "Leitner configuration updated successfully")


def apply_profile_image(session: Session, user: User, file_content: bytes) -> AuthResponse:
    """Store a new profile image and point the user at it."""
    try:
        image_bytes = process_user_profile_image(file_content)
        save_user_image(user.username, image_bytes)
        image_url = f"/assets/users/{user.username}.jpg"
        if user.image_url and user.image_url != image_url:
            delete_user_image_file(user.image_url)
        user.image_url = image_url
        return _save_and_respond(session, user, "Profile image uploaded successfully")
    except Exception as error:
        raise InfrastructureError(f"Failed to upload profile image: {str(error)}") from error


def update_daily_goal(
    session: Session, user: User, update_data: UpdateDailyGoalRequest
) -> AuthResponse:
    """Update user's daily training goal."""
    if update_data.daily_goal not in DAILY_GOAL_ALLOWED_VALUES:
        raise ValidationError(f"daily_goal must be one of: {DAILY_GOAL_ALLOWED_VALUES}")
    user.daily_goal = update_data.daily_goal
    return _save_and_respond(session, user, "Daily goal updated successfully")


def check_username_available(
    session: Session, user: User, username: str
) -> AvailabilityResponse:
    """Check if a username is available (excluding current user's username)."""
    if username == user.username:
        return AvailabilityResponse(available=True)
    existing_user = session.exec(select(User).where(User.username == username)).first()
    return AvailabilityResponse(available=existing_user is None)


def _validated_timezone(raw: str) -> str | None:
    """Accept an IANA zone name or an ``offset:MINUTES`` string."""
    timezone_value = raw.strip() if raw.strip() else None
    if not timezone_value:
        return None
    if timezone_value.startswith("offset:"):
        try:
            offset_minutes = int(timezone_value.split(":", 1)[1])
            if not -720 <= offset_minutes <= 720:
                raise ValueError("Offset out of range")
        except (ValueError, IndexError):
            raise ValidationError(
                'Invalid timezone. Use IANA (e.g. Europe/Brussels) or "offset:MINUTES".'
            ) from None
        return timezone_value
    try:
        from zoneinfo import ZoneInfo

        ZoneInfo(timezone_value)
    except Exception:
        raise ValidationError(
            "Invalid timezone. Use IANA name (e.g. Europe/Brussels)."
        ) from None
    return timezone_value


def _apply_password_change(
    session: Session, user: User, update_data: UpdateProfileRequest
) -> None:
    """Set a new password, requiring the current one when one is already set."""
    if user.password is not None:
        if not update_data.current_password:
            raise ValidationError("Current password is required when updating password")
        if not user.verify_password(update_data.current_password):
            raise AuthenticationError("Current password is incorrect")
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


def update_profile(
    session: Session, user: User, update_data: UpdateProfileRequest
) -> AuthResponse:
    """Update user's profile information (username, email, password, full_name)."""
    if update_data.password is not None:
        _apply_password_change(session, user, update_data)

    if update_data.username is not None and update_data.username != user.username:
        existing_user = session.exec(
            select(User).where(User.username == update_data.username)
        ).first()
        if existing_user:
            raise ValidationError("Username already exists")
        user.username = update_data.username

    if update_data.email is not None and update_data.email.lower() != user.email.lower():
        existing_email = session.exec(
            select(User).where(func.lower(User.email) == update_data.email.lower())
        ).first()
        if existing_email:
            raise ValidationError("Email already exists")
        user.email = update_data.email

    if update_data.full_name is not None:
        user.full_name = update_data.full_name

    if update_data.timezone is not None:
        user.timezone = _validated_timezone(update_data.timezone)

    return _save_and_respond(session, user, "Profile updated successfully")


def get_push_preferences(session: Session, user: User) -> PushPreferencesResponse:
    """Get current user's push notification preferences."""
    session.refresh(user)
    return PushPreferencesResponse(
        push_card_creation_enabled=user.push_card_creation_enabled,
        push_cards_due_enabled=user.push_cards_due_enabled,
        push_daily_reminder_enabled=user.push_daily_reminder_enabled,
        push_trophy_enabled=user.push_trophy_enabled,
        push_sharing_enabled=user.push_sharing_enabled,
        push_friend_requests_enabled=getattr(user, "push_friend_requests_enabled", True),
        daily_reminder_minutes=user.daily_reminder_minutes,
    )


def update_push_preferences(
    session: Session, user: User, update_data: UpdatePushPreferencesRequest
) -> AuthResponse:
    """Update current user's push notification preferences."""
    for field in (
        "push_card_creation_enabled",
        "push_cards_due_enabled",
        "push_daily_reminder_enabled",
        "push_trophy_enabled",
        "push_sharing_enabled",
        "push_friend_requests_enabled",
        "daily_reminder_minutes",
    ):
        value = getattr(update_data, field)
        if value is not None:
            setattr(user, field, value)
    return _save_and_respond(session, user, "Push preferences updated")


def register_device_token(
    session: Session, user: User, body: RegisterDeviceTokenRequest
) -> None:
    """Register or refresh device token for push notifications."""
    now = datetime.utcnow()
    existing = session.exec(
        select(UserDeviceToken).where(UserDeviceToken.token == body.token)
    ).first()
    if existing:
        if existing.user_id != user.id:
            # A device changed hands: reassign rather than duplicate the token.
            existing.user_id = user.id
            existing.last_used_at = now
        else:
            existing.last_used_at = now
            existing.platform = body.platform
        session.add(existing)
    else:
        session.add(
            UserDeviceToken(
                user_id=user.id,
                token=body.token,
                platform=body.platform,
                last_used_at=now,
            )
        )
    session.commit()


def _run_deletion(operation, failure_prefix: str):
    """Map deletion failures onto the status codes these routes have always used."""
    try:
        return operation()
    except ValueError as error:
        raise NotFoundError(str(error)) from error
    except Exception as error:
        raise InfrastructureError(f"{failure_prefix}: {str(error)}") from error


def delete_learning_data(session: Session, user_id: int) -> dict:
    """Delete exercises, user_lemma_script rows, and lessons for a user."""

    def run() -> dict:
        result = delete_user_data(session, user_id)
        return {
            "success": True,
            "message": "User data deleted successfully",
            "exercises_deleted": result["exercises_deleted"],
            "user_lemma_scripts_deleted": result["user_lemma_scripts_deleted"],
            "user_lemmas_deleted": result["user_lemma_scripts_deleted"],
            "lessons_deleted": result["lessons_deleted"],
        }

    return _run_deletion(run, "Failed to delete user data")


def delete_all_data_keep_account(session: Session, user_id: int) -> None:
    """Delete all data tied to the user while keeping the account."""
    _run_deletion(
        lambda: delete_all_user_data_keep_account(session, user_id),
        "Failed to delete all data",
    )


def delete_account(session: Session, user_id: int) -> None:
    """Permanently delete the user's account and owned data."""
    _run_deletion(
        lambda: delete_user_account(session, user_id), "Failed to delete account"
    )
