"""Linking and unlinking third-party sign-in providers.

Two token styles are accepted: a Firebase ID token (preferred, where Firebase
owns the provider list) or a raw provider ID token. The Google and Apple paths
are deliberately not symmetric — see the notes on each function.
"""

from sqlmodel import Session, select

from app.core.exceptions import (
    AuthenticationError,
    AuthorizationError,
    ConflictError,
    NotFoundError,
    ValidationError,
)
from app.models.models import User, UserAuthIdentity
from app.schemas.auth import LinkAppleRequest, LinkGoogleRequest
from app.schemas.common import LinkedAccountsMessageResponse, LinkedAccountsResponse
from app.services.auth_service.payloads import (
    parse_apple_id_payload,
    parse_google_id_payload,
)
from app.services.auth_service.providers import (
    add_unlinked_firebase_provider,
    get_providers,
    linked_providers_response,
    remove_unlinked_firebase_provider,
)
from app.services.auth_service.firebase import (
    get_apple_sub_from_firebase_user,
    get_firebase_user_providers,
    get_google_sub_from_firebase_user,
    verify_firebase_id_token,
)
from app.services.auth_service.oauth import verify_apple_id_token, verify_google_id_token

UNLINKABLE_PROVIDERS = ("password", "google", "apple", "firebase")

__all__ = [
    "get_linked_accounts",
    "link_apple",
    "link_google",
    "unlink_provider",
]


def get_linked_accounts(session: Session, current_user: User) -> LinkedAccountsResponse:
    """Return linked auth providers for the current user."""
    return LinkedAccountsResponse(providers=linked_providers_response(session, current_user))


def _existing_identity(session: Session, provider: str, sub: str) -> UserAuthIdentity | None:
    return session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.provider == provider,
            UserAuthIdentity.provider_user_id == sub,
        )
    ).first()


def _require_matching_firebase_uid(token: str, current_user: User, *, on_invalid_token) -> str:
    """Verify a Firebase token belongs to the signed-in user and return its uid."""
    try:
        claims = verify_firebase_id_token(token)
    except ValueError as error:
        raise on_invalid_token(str(error)) from error
    uid = claims.get("uid")
    if uid != current_user.firebase_uid:
        raise AuthorizationError("Firebase token does not match the current user")
    return uid


def _attach_identity(
    session: Session,
    current_user: User,
    provider: str,
    sub: str,
    email: str | None,
) -> None:
    session.add(
        UserAuthIdentity(
            user_id=current_user.id,
            provider=provider,
            provider_user_id=sub,
            email=email,
        )
    )
    remove_unlinked_firebase_provider(current_user, provider)
    session.add(current_user)
    session.commit()


def link_google(
    session: Session, current_user: User, body: LinkGoogleRequest
) -> LinkedAccountsMessageResponse:
    """Link Google account to the current user.

    An invalid Firebase token is a 401 here (the Apple path returns 400).
    """
    sub: str | None = None
    email: str | None = None

    if body.firebase_id_token and current_user.firebase_uid:
        uid = _require_matching_firebase_uid(
            body.firebase_id_token, current_user, on_invalid_token=AuthenticationError
        )
        sub, email = get_google_sub_from_firebase_user(uid)
        if not sub:
            if "google" in get_firebase_user_providers(uid):
                # Firebase reports Google linked without exposing a sub: just
                # clear any local "unlinked" marker.
                remove_unlinked_firebase_provider(current_user, "google")
                session.add(current_user)
                session.commit()
                return LinkedAccountsMessageResponse(
                    message="Google account linked",
                    providers=linked_providers_response(session, current_user),
                )
            raise ValidationError(
                "Google is not linked on this Firebase user. Complete Google sign-in in the app first."
            )
    elif body.id_token:
        try:
            payload = verify_google_id_token(body.id_token)
        except ValueError as error:
            raise ValidationError(str(error)) from error
        parsed_sub, parsed_email = parse_google_id_payload(payload)
        sub = parsed_sub
        email = parsed_email or None
    else:
        raise ValidationError("Provide either firebase_id_token (recommended) or id_token")

    existing = _existing_identity(session, "google", sub)
    if existing:
        if existing.user_id != current_user.id:
            raise ConflictError("This Google account is already linked to another user")
        # Unlike the Apple path, this reports the DB provider list.
        return LinkedAccountsMessageResponse(
            message="Google account is already linked",
            providers=get_providers(session, current_user),
        )

    _attach_identity(session, current_user, "google", sub, email)
    return LinkedAccountsMessageResponse(
        message="Google account linked",
        providers=linked_providers_response(session, current_user),
    )


def link_apple(
    session: Session, current_user: User, body: LinkAppleRequest
) -> LinkedAccountsMessageResponse:
    """Link Apple account to the current user.

    An invalid Firebase token is a 400 here (the Google path returns 401).
    """
    sub: str | None = None
    email: str | None = None

    if body.firebase_id_token and current_user.firebase_uid:
        uid = _require_matching_firebase_uid(
            body.firebase_id_token, current_user, on_invalid_token=ValidationError
        )
        sub, email = get_apple_sub_from_firebase_user(uid)
        if not sub:
            raise ValidationError(
                "Apple is not linked on this Firebase user. Complete Sign in with Apple in the app first."
            )
    elif body.id_token:
        try:
            payload = verify_apple_id_token(body.id_token)
        except ValueError as error:
            raise ValidationError(str(error)) from error
        parsed_sub, parsed_email = parse_apple_id_payload(payload, fallback_email=body.email)
        sub = parsed_sub
        email = parsed_email or None
    else:
        raise ValidationError("Provide id_token or firebase_id_token")

    if not sub:
        raise ValidationError("Invalid Apple token")

    existing = _existing_identity(session, "apple", sub)
    if existing:
        if existing.user_id != current_user.id:
            raise ConflictError("This Apple account is already linked to another user")
        return LinkedAccountsMessageResponse(
            message="Apple account is already linked",
            providers=linked_providers_response(session, current_user),
        )

    _attach_identity(session, current_user, "apple", sub, email)
    return LinkedAccountsMessageResponse(
        message="Apple account linked",
        providers=linked_providers_response(session, current_user),
    )


def _providers_including_unlinked(session: Session, current_user: User) -> list[str]:
    """Provider list used for the "can this be unlinked" check.

    Unlike ``linked_providers_response`` this does not drop locally-unlinked
    Firebase providers, so a provider can always be unlinked once.
    """
    if current_user.firebase_uid:
        providers = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in providers:
            providers = list(providers) + ["password"]
        return list(providers)
    return get_providers(session, current_user)


def unlink_provider(
    session: Session, current_user: User, provider: str
) -> LinkedAccountsMessageResponse:
    """Unlink an auth provider. At least one method must remain."""
    if provider not in UNLINKABLE_PROVIDERS:
        raise ValidationError("Invalid provider")

    current_providers = _providers_including_unlinked(session, current_user)
    if provider not in current_providers:
        raise NotFoundError("Provider not linked")
    if len(current_providers) <= 1:
        raise ValidationError("Cannot unlink the last sign-in method. Link another method first.")

    identity = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.user_id == current_user.id,
            UserAuthIdentity.provider == provider,
        )
    ).first()
    if identity:
        session.delete(identity)

    if provider == "password":
        current_user.password = None
        session.add(current_user)
    elif current_user.firebase_uid and provider in ("google", "apple"):
        # Firebase keeps reporting the provider, so remember it was unlinked here.
        add_unlinked_firebase_provider(current_user, provider)
        session.add(current_user)

    session.commit()
    return LinkedAccountsMessageResponse(
        message=f"{provider} unlinked",
        providers=linked_providers_response(session, current_user),
    )
