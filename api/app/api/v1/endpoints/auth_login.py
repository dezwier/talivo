"""Sign-in: trade a Firebase ID token for an app session.

Contract: learnfromdata shared/account/SPEC.md; the rules come from the shared
lfd-account package. The app and the admin web sign in with Firebase; there
are no password hashes or identity rows here.
"""

from fastapi import APIRouter, Depends, HTTPException, status
from lfd_account import EMAIL_IN_USE, Claims, EmailInUse, InvalidToken, sign_in, verify_id_token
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
from app.services.topic_service.default_subscriptions import ensure_default_topic_subscriptions

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/firebase", response_model=AuthResponse)
async def login_firebase(
    body: FirebaseLoginRequest,
    session: Session = Depends(get_session),
):
    """Exchange a Firebase ID token for an app session, creating the user if new."""
    try:
        claims = verify_id_token(body.id_token)
    except InvalidToken as error:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(error)) from error

    def create(c: Claims) -> User:
        lang_native = (body.native_language or "").strip() or "en"
        lang_learning = (body.learning_language or "").strip()
        ensure_valid_language_codes(session, lang_native, lang_learning)
        return User(
            username=generate_unique_username(session, c.email or "", fallback_prefix="user"),
            email=c.email or f"firebase_{c.uid}@placeholder.local",
            firebase_uid=c.uid,
            lang_native=lang_native,
            lang_learning=lang_learning,
            full_name=c.name or (c.email.split("@")[0] if c.email else None),
            image_url=c.picture,
        )

    try:
        result = sign_in(
            claims,
            by_uid=lambda uid: session.exec(select(User).where(User.firebase_uid == uid)).first(),
            by_email=lambda email: session.exec(
                select(User).where(func.lower(User.email) == email)
            ).first(),
            create=create,
        )
    except EmailInUse:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=EMAIL_IN_USE)

    user = result.user
    session.add(user)
    session.commit()
    session.refresh(user)
    if result.created:
        ensure_default_topic_subscriptions(session, user.id)
    return create_auth_response_with_new_token(session, user, "Login successful")
