"""Auth login endpoints."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import func, or_
from sqlmodel import Session, select

from app.api.v1.endpoints.auth_shared import (
    auth_response_for_user,
    create_auth_response_with_new_token,
    ensure_firebase_provider_synced,
    ensure_valid_language_codes,
    generate_unique_username,
    parse_apple_id_payload,
    parse_google_id_payload,
    unlinked_firebase_providers_set,
)
from app.core.database import get_session
from app.core.security import create_access_token
from app.models.models import User, UserAuthIdentity
from app.schemas.auth import (
    AppleLoginRequest,
    AuthResponse,
    FirebaseLoginRequest,
    GoogleLoginRequest,
    LoginRequest,
    RegisterRequest,
)
from app.services.auth_login_service import (
    create_oauth_user_with_identity,
    ensure_password_identity,
    try_link_firebase_identity_for_password_login,
)
from app.services.topic_service.default_subscriptions import ensure_default_topic_subscriptions
from app.services.firebase_auth import verify_firebase_id_token
from app.services.oauth_verification import verify_apple_id_token, verify_google_id_token

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/firebase", response_model=AuthResponse)
async def login_firebase(
    body: FirebaseLoginRequest,
    session: Session = Depends(get_session),
):
    """Exchange Firebase ID token for app JWT. Login or register (create user if new)."""
    try:
        claims = verify_firebase_id_token(body.id_token)
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(error),
        ) from error

    uid = claims["uid"]
    email = claims.get("email") or ""
    name = claims.get("name")
    sign_in_provider = claims.get("sign_in_provider")

    user = session.exec(select(User).where(User.firebase_uid == uid)).first()
    if user:
        if sign_in_provider and sign_in_provider in unlinked_firebase_providers_set(user):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail={
                    "code": "provider_disconnected",
                    "message": "This sign-in method was disconnected. Sign in with your password or another linked method, then you can link it again in Account Settings.",
                },
            )
        ensure_firebase_provider_synced(session, user, uid, sign_in_provider)
        session.commit()
        return create_auth_response_with_new_token(session, user, "Login successful")

    default_lang = "en"
    lang_native = (body.native_language or "").strip() or default_lang
    lang_learning = (body.learning_language or "").strip()
    ensure_valid_language_codes(session, lang_native, lang_learning)

    username = generate_unique_username(session, email, fallback_prefix="user")
    user_email = email or f"firebase_{uid}@placeholder.local"
    new_user = create_oauth_user_with_identity(
        session,
        provider="firebase",
        provider_user_id=uid,
        username=username,
        email=user_email,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=name or (email.split("@")[0] if email else None),
        image_url=claims.get("picture"),
        firebase_uid=uid,
    )
    ensure_firebase_provider_synced(session, new_user, uid, claims.get("sign_in_provider"))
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


@router.post("/register", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
async def register(
    register_data: RegisterRequest,
    session: Session = Depends(get_session),
):
    """Register a new user."""
    existing_user = session.exec(select(User).where(User.username == register_data.username)).first()
    if existing_user:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Username already exists")

    # Emails are case-insensitive for login/Firebase; normalize so case variants
    # cannot bypass the unique email check and collide on Firebase Auth.
    email_normalized = str(register_data.email).strip().lower()
    existing_email = session.exec(
        select(User).where(func.lower(User.email) == email_normalized)
    ).first()
    if existing_email:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Email already exists")

    learning_lang_code = register_data.learning_language or ""
    ensure_valid_language_codes(session, register_data.native_language, learning_lang_code)

    hashed_password = User.hash_password(register_data.password)
    new_user = User(
        username=register_data.username,
        email=email_normalized,
        password=hashed_password,
        lang_native=register_data.native_language,
        lang_learning=learning_lang_code,
        full_name=register_data.full_name,
        image_url=None,
        leitner_interval_start=5,
        daily_goal=10,
    )
    session.add(new_user)
    session.commit()
    session.refresh(new_user)

    access_token = create_access_token(data={"sub": str(new_user.id)})
    session.add(
        UserAuthIdentity(
            user_id=new_user.id,
            provider="password",
            provider_user_id=str(new_user.id),
        )
    )
    session.commit()
    ensure_default_topic_subscriptions(session, new_user.id)
    return auth_response_for_user(session, new_user, access_token, "Registration successful")


@router.post("/google", response_model=AuthResponse)
async def login_google(
    body: GoogleLoginRequest,
    session: Session = Depends(get_session),
):
    """Login or register with Google ID token."""
    try:
        payload = verify_google_id_token(body.id_token)
    except ValueError as error:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(error)) from error

    sub, email = parse_google_id_payload(payload)
    full_name = payload.get("name") or (payload.get("email") and payload["email"].split("@")[0])

    identity = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.provider == "google",
            UserAuthIdentity.provider_user_id == sub,
        )
    ).first()
    if identity:
        user = session.get(User, identity.user_id)
        if user:
            return create_auth_response_with_new_token(session, user, "Login successful")

    if email:
        existing_user = session.exec(select(User).where(func.lower(User.email) == email)).first()
        if existing_user:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail={
                    "code": "google_account_not_linked",
                    "message": "This Google account isn't linked to sign-in. Sign in with your password or another method and link Google in Account Settings, or choose a different Google account.",
                },
            )

    if body.login_only:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={
                "code": "account_not_found",
                "message": "This email is not registered. Please go to the Sign up tab to create an account.",
            },
        )

    default_lang = "en"
    lang_native = (body.native_language or "").strip() or default_lang
    lang_learning = (body.learning_language or "").strip()
    ensure_valid_language_codes(session, lang_native, lang_learning)

    username = generate_unique_username(session, email, fallback_prefix="user")
    user_email = email or f"google_{sub}@placeholder.local"
    new_user = create_oauth_user_with_identity(
        session,
        provider="google",
        provider_user_id=sub,
        username=username,
        email=user_email,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=full_name,
    )
    return create_auth_response_with_new_token(session, new_user, "Login successful")


@router.post("/apple", response_model=AuthResponse)
async def login_apple(
    body: AppleLoginRequest,
    session: Session = Depends(get_session),
):
    """Login or register with Apple ID token."""
    try:
        payload = verify_apple_id_token(body.id_token)
    except ValueError as error:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(error)) from error
    sub, email = parse_apple_id_payload(payload, fallback_email=body.email)
    full_name = body.full_name or (email.split("@")[0] if email else None)

    identity = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.provider == "apple",
            UserAuthIdentity.provider_user_id == sub,
        )
    ).first()
    if identity:
        user = session.get(User, identity.user_id)
        if user:
            return create_auth_response_with_new_token(session, user, "Login successful")

    if email:
        existing_user = session.exec(select(User).where(func.lower(User.email) == email)).first()
        if existing_user:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail={
                    "code": "apple_account_not_linked",
                    "message": "This Apple account isn't linked to sign-in. Sign in with your password or another method and link Apple in Account Settings, or use a different Apple ID.",
                },
            )

    if body.login_only:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={
                "code": "account_not_found",
                "message": "This email is not registered. Please go to the Sign up tab to create an account.",
            },
        )

    default_lang = "en"
    lang_native = (body.native_language or "").strip() or default_lang
    lang_learning = (body.learning_language or "").strip()
    ensure_valid_language_codes(session, lang_native, lang_learning)

    username = generate_unique_username(session, email, fallback_prefix="apple_user")
    user_email = email or f"apple_{sub}@placeholder.local"
    new_user = create_oauth_user_with_identity(
        session,
        provider="apple",
        provider_user_id=sub,
        username=username,
        email=user_email,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=full_name,
    )
    return create_auth_response_with_new_token(session, new_user, "Login successful")
