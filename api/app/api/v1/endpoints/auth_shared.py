import uuid
from typing import Any

from fastapi import HTTPException, status
from sqlmodel import Session, select

from app.core.security import create_access_token
from app.models.models import Language, User, UserAuthIdentity
from app.schemas.auth import AuthResponse, UserResponse
from app.services.firebase_auth import get_firebase_user_providers
from app.services.language_availability_service import assert_language_enabled
from app.services.subscription_service import is_user_subscriber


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
        image_url=user.image_url,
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


def ensure_valid_language_codes(
    session: Session,
    lang_native: str,
    lang_learning: str,
) -> None:
    native_lang_row = session.exec(select(Language).where(Language.code == lang_native)).first()
    if not native_lang_row:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid language code: {lang_native}",
        )
    try:
        assert_language_enabled(session, lang_native, field="native_language")
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc
    if lang_learning:
        learning_lang_row = session.exec(select(Language).where(Language.code == lang_learning)).first()
        if not learning_lang_row:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid language code: {lang_learning}",
            )
        try:
            assert_language_enabled(session, lang_learning, field="learning_language")
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc


def generate_unique_username(session: Session, email: str, fallback_prefix: str = "user") -> str:
    base_username = (email.split("@")[0] if email else fallback_prefix).replace(".", "_")[:30] or "user"
    username = base_username
    n = 0
    while session.exec(select(User).where(User.username == username)).first():
        n += 1
        username = f"{base_username}{n}" if n > 0 else f"{base_username}_{uuid.uuid4().hex[:8]}"
    return username


def parse_google_id_payload(payload: dict[str, Any]) -> tuple[str, str]:
    """Return normalized (sub, email) from Google ID payload."""
    sub = (payload.get("sub") or "").strip()
    email = (payload.get("email") or "").strip().lower()
    if not sub:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid Google token")
    return sub, email


def parse_apple_id_payload(
    payload: dict[str, Any],
    fallback_email: str | None = None,
) -> tuple[str, str]:
    """Return normalized (sub, email) from Apple ID payload."""
    sub = (payload.get("sub") or "").strip()
    email_from_token = (payload.get("email") or "").strip().lower()
    email = email_from_token or (fallback_email or "").strip().lower()
    if not sub:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid Apple token")
    return sub, email


def ensure_firebase_provider_synced(
    session: Session,
    user: User,
    firebase_uid: str,
    sign_in_provider: str | None,
) -> None:
    """Ensure we have a UserAuthIdentity for the sign-in provider when user signed in via Firebase."""
    if not sign_in_provider or sign_in_provider not in ("google", "apple", "password"):
        return
    existing = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.user_id == user.id,
            UserAuthIdentity.provider == sign_in_provider,
        )
    ).first()
    if existing:
        return
    session.add(
        UserAuthIdentity(
            user_id=user.id,
            provider=sign_in_provider,
            provider_user_id=firebase_uid,
            email=user.email,
        )
    )


def get_providers(session: Session, user: User) -> list[str]:
    """Return list of linked provider names for user (from DB only)."""
    identities = session.exec(
        select(UserAuthIdentity.provider).where(UserAuthIdentity.user_id == user.id)
    ).all()
    providers = list(identities)
    if user.password is not None and "password" not in providers:
        providers.append("password")
    return providers


def unlinked_firebase_providers_set(user: User) -> set[str]:
    """Parse user.unlinked_firebase_providers into a set of provider names."""
    raw = (user.unlinked_firebase_providers or "").strip()
    if not raw:
        return set()
    return {p.strip() for p in raw.split(",") if p.strip()}


def linked_providers_response(session: Session, current_user: User) -> list[str]:
    """Same provider list as GET /linked-accounts (Firebase when firebase_uid, else DB)."""
    if current_user.firebase_uid:
        providers_after = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in providers_after:
            providers_after = list(providers_after) + ["password"]
        unlinked = unlinked_firebase_providers_set(current_user)
        return [p for p in providers_after if p not in unlinked]
    return get_providers(session, current_user)


def add_unlinked_firebase_provider(user: User, provider: str) -> None:
    """Add provider to user.unlinked_firebase_providers (after unlink)."""
    providers = unlinked_firebase_providers_set(user)
    if provider not in providers:
        providers.add(provider)
        user.unlinked_firebase_providers = ",".join(sorted(providers))


def remove_unlinked_firebase_provider(user: User, provider: str) -> None:
    """Remove provider from user.unlinked_firebase_providers (after link)."""
    providers = unlinked_firebase_providers_set(user)
    if provider in providers:
        providers.discard(provider)
        user.unlinked_firebase_providers = ",".join(sorted(providers)) if providers else None
