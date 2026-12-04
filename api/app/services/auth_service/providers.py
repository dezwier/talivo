"""Linked-identity provider state.

Firebase is authoritative for users that have a ``firebase_uid``; the
``UserAuthIdentity`` rows cover the rest.
"""

from sqlmodel import Session, select

from app.models.models import User, UserAuthIdentity
from app.services.auth_service.firebase import (
    get_firebase_user_providers,
    unlink_firebase_providers,
)

__all__ = [
    "ensure_firebase_provider_synced",
    "get_providers",
    "linked_providers_response",
    "reconcile_unlinked_providers",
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


def reconcile_unlinked_providers(user: User) -> set[str]:
    """Turn legacy "unlinked" markers into real Firebase unlinks, then clear them.

    Clients before lfd_account unlinked Google/Apple only in the app DB and
    recorded it in ``unlinked_firebase_providers``. Firebase is now the only
    provider list, so the marker is applied there once. Returns the marked
    providers, also when Firebase could not be updated (the marker then stays
    for the next sign-in).
    """
    raw = (user.unlinked_firebase_providers or "").strip()
    if not raw or not user.firebase_uid:
        return set()
    providers = {p.strip() for p in raw.split(",") if p.strip()}
    try:
        unlink_firebase_providers(user.firebase_uid, sorted(providers))
    except ValueError:
        return providers
    user.unlinked_firebase_providers = None
    return providers


def linked_providers_response(session: Session, current_user: User) -> list[str]:
    """Linked sign-in methods: Firebase when the user has a uid, else the DB."""
    if current_user.firebase_uid:
        providers = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in providers:
            providers = list(providers) + ["password"]
        return list(providers)
    return get_providers(session, current_user)
