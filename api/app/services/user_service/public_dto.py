"""Public user DTOs for lists, leaderboards, and other-profile payloads."""

from lfd_account import resolve_avatar

from app.models.models import User
from app.schemas.auth import PublicUserResponse


def public_user_response(user: User, *, is_subscriber: bool) -> PublicUserResponse:
    """Build a public user DTO with no email, admin flag, timezone, or push prefs."""
    return PublicUserResponse(
        id=user.id,
        username=user.username,
        lang_native=user.lang_native,
        lang_learning=user.lang_learning,
        created_at=user.created_at.isoformat(),
        full_name=user.full_name,
        avatar=resolve_avatar(user.avatar, user.id),
        is_subscriber=is_subscriber,
        trophy_write_count=getattr(user, "trophy_write_count", 0),
        trophy_learn_count=getattr(user, "trophy_learn_count", 0),
        trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
    )
