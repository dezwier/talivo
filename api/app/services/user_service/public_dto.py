"""Public user DTOs for lists, leaderboards, and other-profile payloads."""

from app.models.models import User
from app.schemas.auth import PublicUserResponse
from app.services.object_storage import public_asset_url


def public_user_response(user: User, *, is_subscriber: bool) -> PublicUserResponse:
    """Build a public user DTO with no email, admin flag, timezone, or push prefs."""
    return PublicUserResponse(
        id=user.id,
        username=user.username,
        lang_native=user.lang_native,
        lang_learning=user.lang_learning,
        created_at=user.created_at.isoformat(),
        full_name=user.full_name,
        image_url=public_asset_url(user.image_url),
        is_subscriber=is_subscriber,
        trophy_write_count=getattr(user, "trophy_write_count", 0),
        trophy_learn_count=getattr(user, "trophy_learn_count", 0),
        trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
    )
