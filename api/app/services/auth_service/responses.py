"""Auth/user response DTO assembly."""

from sqlmodel import Session

from app.core.security import create_access_token
from app.models.models import User
from app.schemas.auth import AuthResponse, UserResponse
from app.services.object_storage import public_asset_url
from app.services.subscription_service.service import is_user_subscriber

__all__ = [
    "auth_response_for_user",
    "create_auth_response_with_new_token",
    "user_to_response",
]


def user_to_response(session: Session, user: User) -> UserResponse:
    """Build UserResponse from User (including push preferences and trophy counts)."""
    return UserResponse(
        id=user.id,
        username=user.username,
        email=user.email,
        lang_native=user.lang_native,
        lang_learning=user.lang_learning,
        created_at=user.created_at.isoformat(),
        full_name=user.full_name,
        image_url=public_asset_url(user.image_url),
        leitner_interval_start=user.leitner_interval_start,
        daily_goal=user.daily_goal,
        is_subscriber=is_user_subscriber(session, user.id),
        is_admin=user.is_admin,
        timezone=user.timezone,
        trophy_write_count=getattr(user, "trophy_write_count", 0),
        trophy_learn_count=getattr(user, "trophy_learn_count", 0),
        trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
        push_card_creation_enabled=getattr(user, "push_card_creation_enabled", False),
        push_cards_due_enabled=getattr(user, "push_cards_due_enabled", False),
        push_daily_reminder_enabled=getattr(user, "push_daily_reminder_enabled", False),
        push_trophy_enabled=getattr(user, "push_trophy_enabled", False),
        push_sharing_enabled=getattr(user, "push_sharing_enabled", False),
        push_friend_requests_enabled=getattr(user, "push_friend_requests_enabled", False),
        daily_reminder_minutes=getattr(user, "daily_reminder_minutes", 480),
    )


def auth_response_for_user(session: Session, user: User, access_token: str, message: str) -> AuthResponse:
    """Build AuthResponse from User."""
    return AuthResponse(
        user=user_to_response(session, user),
        access_token=access_token,
        message=message,
    )


def create_auth_response_with_new_token(session: Session, user: User, message: str) -> AuthResponse:
    access_token = create_access_token(data={"sub": str(user.id)})
    return auth_response_for_user(session, user, access_token, message)
