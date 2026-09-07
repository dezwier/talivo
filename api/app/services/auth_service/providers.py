"""Linked-identity provider state.

Firebase is authoritative for users that have a ``firebase_uid``; the
``UserAuthIdentity`` rows cover the rest. ``unlinked_firebase_providers`` records
providers the user unlinked locally that Firebase still reports.
"""

from sqlmodel import Session, select

from app.models.models import User, UserAuthIdentity
from app.services.auth_service.firebase import get_firebase_user_providers

__all__ = [
    "add_unlinked_firebase_provider",
    "ensure_firebase_provider_synced",
    "get_providers",
    "linked_providers_response",
    "remove_unlinked_firebase_provider",
    "unlinked_firebase_providers_set",
]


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
