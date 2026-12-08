"""Sign-in: POST /auth/firebase trades a Firebase ID token for an app session.

The route and its rules are the shared lfd-account (learnfromdata shared/account/SPEC.md);
Talivo only says how a new user starts and what the response holds.
"""

from lfd_account import Claims, firebase_router
from sqlmodel import Session

from app.core.analytics import analytics
from app.core.database import get_session
from app.models.models import User
from app.schemas.auth import AuthResponse, FirebaseLoginRequest
from app.services.auth_service import (
    create_auth_response_with_new_token,
    ensure_valid_language_codes,
    generate_unique_username,
)
from app.services.topic_service.default_subscriptions import ensure_default_topic_subscriptions


def _create(session: Session, claims: Claims, body: FirebaseLoginRequest) -> User:
    lang_native = (body.native_language or "").strip() or "en"
    lang_learning = (body.learning_language or "").strip()
    ensure_valid_language_codes(session, lang_native, lang_learning)
    return User(
        username=generate_unique_username(session, claims.email or "", fallback_prefix="user"),
        email=claims.email or f"firebase_{claims.uid}@placeholder.local",
        firebase_uid=claims.uid,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=claims.name or (claims.email.split("@")[0] if claims.email else None),
        image_url=claims.picture,
    )


def _after_create(session: Session, user: User) -> None:
    ensure_default_topic_subscriptions(session, user.id)
    analytics.track(user.id, "signed_up", {"learning": user.lang_learning or None})


router = firebase_router(
    model=User,
    get_session=get_session,
    body_model=FirebaseLoginRequest,
    create=_create,
    respond=lambda session, user: create_auth_response_with_new_token(session, user, "Login successful"),
    response_model=AuthResponse,
    after_create=lambda session, user: _after_create(session, user),
)
