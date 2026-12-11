
"""Profile, preference, and account-data operations behind the /auth endpoints."""

from sqlmodel import Session, select

from app.core.exceptions import (
    InfrastructureError,
    NotFoundError,
    ValidationError,
)
from app.models.models import Language, User
from app.schemas.auth import (
    AiModelChoice,
    AiModelsResponse,
    AuthResponse,
    PushPreferencesResponse,
    UpdateAiModelsRequest,
    UpdateDailyGoalRequest,
    UpdateLeitnerConfigRequest,
    UpdateProfileRequest,
    UpdatePushPreferencesRequest,
    UpdateUserLanguagesRequest,
)
from app.services.ai_model_service import NEWEST, admin_models, normalize_preference
from app.services.auth_service.responses import user_to_response
from app.services.language_availability_service import assert_language_enabled
from app.services.user_service import (
    delete_all_user_data_keep_account,
    delete_user_account,
)

__all__ = [
    "get_ai_models",
    "update_ai_models",
    "delete_account",
    "delete_all_data_keep_account",
    "get_push_preferences",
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


def update_daily_goal(
    session: Session, user: User, update_data: UpdateDailyGoalRequest
) -> AuthResponse:
    """Update user's daily training goal."""
    if update_data.daily_goal not in DAILY_GOAL_ALLOWED_VALUES:
        raise ValidationError(f"daily_goal must be one of: {DAILY_GOAL_ALLOWED_VALUES}")
    user.daily_goal = update_data.daily_goal
    return _save_and_respond(session, user, "Daily goal updated successfully")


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


def update_profile(
    session: Session, user: User, update_data: UpdateProfileRequest
) -> AuthResponse:
    """Update username, full name, avatar and timezone. Email and password live in Firebase."""
    if update_data.username is not None and update_data.username != user.username:
        existing_user = session.exec(
            select(User).where(User.username == update_data.username)
        ).first()
        if existing_user:
            raise ValidationError("Username already exists")
        user.username = update_data.username

    if update_data.full_name is not None:
        user.full_name = update_data.full_name

    if update_data.avatar is not None:
        user.avatar = update_data.avatar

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


def get_ai_models(session: Session, user: User) -> AiModelsResponse:
    """The user's text and image model picks and the models they can pick."""
    session.refresh(user)
    return AiModelsResponse(
        text=AiModelChoice(selected=user.ai_text_model or NEWEST, options=admin_models("text")),
        image=AiModelChoice(selected=user.ai_image_model or NEWEST, options=admin_models("image")),
    )


def update_ai_models(session: Session, user: User, update_data: UpdateAiModelsRequest) -> AiModelsResponse:
    """Pin a model per kind, or follow the newest ("newest"); unknown models are refused."""
    for field, kind in (("text_model", "text"), ("image_model", "image")):
        if field not in update_data.model_fields_set:
            continue
        model = normalize_preference(getattr(update_data, field))
        if model is not None and model not in admin_models(kind):
            raise ValidationError(f"Unknown {kind} model: {model}")
        setattr(user, f"ai_{field}", model)
    session.add(user)
    session.commit()
    return get_ai_models(session, user)


def _run_deletion(operation, failure_prefix: str):
    """Map deletion failures onto the status codes these routes have always used."""
    try:
        return operation()
    except ValueError as error:
        raise NotFoundError(str(error)) from error
    except Exception as error:
        raise InfrastructureError(f"{failure_prefix}: {str(error)}") from error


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
