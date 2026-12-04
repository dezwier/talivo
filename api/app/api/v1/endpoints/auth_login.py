"""Sign-in: trade a Firebase ID token for an app session.

Contract: learnfromdata shared/account/SPEC.md. The app and the admin web sign
in with Firebase; there are no password hashes or identity rows here.
"""

import logging

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import func
from sqlmodel import Session, select

from app.services.auth_service import (
    create_auth_response_with_new_token,
    ensure_valid_language_codes,
    generate_unique_username,
)
from app.core.database import get_session
from app.models.models import User
from app.schemas.auth import AuthResponse, FirebaseLoginRequest
from app.services.auth_service.firebase import verify_firebase_id_token
from app.services.topic_service.default_subscriptions import ensure_default_topic_subscriptions

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/auth", tags=["auth"])

_EMAIL_IN_USE = {
    "code": "email_in_use",
    "message": "This email already belongs to another account. Sign in with that account instead.",
}


def _user_by_email(session: Session, email: str) -> User | None:
    return session.exec(select(User).where(func.lower(User.email) == email)).first()


def _sync_verified_email(session: Session, user: User, email: str | None, verified: bool) -> None:
    """A verified Firebase email is the account email: this is how email changes arrive."""
    if not email or not verified or (user.email or "").lower() == email:
        return
    owner = _user_by_email(session, email)
    if owner is not None and owner.id != user.id:
        logger.warning("Verified email of user %s is taken by user %s; not synced", user.id, owner.id)
        return
    user.email = email
    session.add(user)


@router.post("/firebase", response_model=AuthResponse)
async def login_firebase(
    body: FirebaseLoginRequest,
    session: Session = Depends(get_session),
):
    """Exchange a Firebase ID token for an app session, creating the user if new."""
    try:
        claims = verify_firebase_id_token(body.id_token)
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(error),
        ) from error

    uid = claims["uid"]
    email = claims.get("email")
    verified = claims.get("email_verified", False)

    user = session.exec(select(User).where(User.firebase_uid == uid)).first()
    if user is None and email:
        existing = _user_by_email(session, email)
        if existing is not None:
            # A pre-Firebase account (no uid yet) is adopted when the token
            # proves the email; any other clash is a different account.
            if existing.firebase_uid is not None or not verified:
                raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=_EMAIL_IN_USE)
            existing.firebase_uid = uid
            session.add(existing)
            user = existing

    if user is not None:
        _sync_verified_email(session, user, email, verified)
        session.add(user)
        session.commit()
        return create_auth_response_with_new_token(session, user, "Login successful")

    lang_native = (body.native_language or "").strip() or "en"
    lang_learning = (body.learning_language or "").strip()
    ensure_valid_language_codes(session, lang_native, lang_learning)

    name = claims.get("name")
    new_user = User(
        username=generate_unique_username(session, email or "", fallback_prefix="user"),
        email=email or f"firebase_{uid}@placeholder.local",
        firebase_uid=uid,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=name or (email.split("@")[0] if email else None),
        image_url=claims.get("picture"),
    )
    session.add(new_user)
    session.commit()
    session.refresh(new_user)
    ensure_default_topic_subscriptions(session, new_user.id)
    return create_auth_response_with_new_token(session, new_user, "Login successful")
