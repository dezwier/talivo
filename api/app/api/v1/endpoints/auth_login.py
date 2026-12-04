"""Auth login endpoints.

Apps sign in with Firebase (shared/account/SPEC.md in learnfromdata) and trade
the ID token for an app session here. ``/login`` remains for the admin web.
"""

import logging

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import func, or_
from sqlmodel import Session, select

from app.services.auth_service import (
    auth_response_for_user,
    create_auth_response_with_new_token,
    ensure_firebase_provider_synced,
    ensure_valid_language_codes,
    generate_unique_username,
    reconcile_unlinked_providers,
)
from app.core.database import get_session
from app.core.security import create_access_token
from app.models.models import User
from app.schemas.auth import (
    AuthResponse,
    FirebaseLoginRequest,
    LoginRequest,
)
from app.services.auth_service.login import (
    create_oauth_user_with_identity,
    ensure_password_identity,
    try_link_firebase_identity_for_password_login,
)
from app.services.auth_service.firebase import verify_firebase_id_token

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
    sign_in_provider = claims.get("sign_in_provider")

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
        if sign_in_provider in reconcile_unlinked_providers(user):
            session.add(user)
            session.commit()
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail={
                    "code": "provider_disconnected",
                    "message": "This sign-in method was disconnected. Sign in with another method, then link it again in Account Settings.",
                },
            )
        _sync_verified_email(session, user, email, verified)
        ensure_firebase_provider_synced(session, user, uid, sign_in_provider)
        session.add(user)
        session.commit()
        return create_auth_response_with_new_token(session, user, "Login successful")

    lang_native = (body.native_language or "").strip() or "en"
    lang_learning = (body.learning_language or "").strip()
    ensure_valid_language_codes(session, lang_native, lang_learning)

    name = claims.get("name")
    new_user = create_oauth_user_with_identity(
        session,
        provider="firebase",
        provider_user_id=uid,
        username=generate_unique_username(session, email or "", fallback_prefix="user"),
        email=email or f"firebase_{uid}@placeholder.local",
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=name or (email.split("@")[0] if email else None),
        image_url=claims.get("picture"),
        firebase_uid=uid,
    )
    ensure_firebase_provider_synced(session, new_user, uid, sign_in_provider)
    session.commit()
    return create_auth_response_with_new_token(session, new_user, "Login successful")


@router.post("/login", response_model=AuthResponse)
async def login(
    login_data: LoginRequest,
    session: Session = Depends(get_session),
):
    """Login with username/email and password."""
    login_input = login_data.username.strip()
    login_input_lower = login_input.lower()
    statement = select(User).where(
        or_(
            User.username == login_input,
            func.lower(User.email) == login_input_lower,
        )
    )
    user = session.exec(statement).first()
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid username/email or password",
        )
    if not user.verify_password(login_data.password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid username/email or password",
        )

    try_link_firebase_identity_for_password_login(
        session,
        user=user,
        password=login_data.password,
    )
    ensure_password_identity(session, user=user)

    access_token = create_access_token(data={"sub": str(user.id)})
    return auth_response_for_user(session, user, access_token, "Login successful")
