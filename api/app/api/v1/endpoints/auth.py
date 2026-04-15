import uuid
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, status, File, UploadFile, Query
from sqlmodel import Session, select
from sqlalchemy import or_, func
from app.core.database import get_session
from app.core.security import create_access_token, get_current_user
from app.models.models import User, UserAuthIdentity, UserDeviceToken, Language
from app.schemas.auth import (
    LoginRequest, RegisterRequest, AuthResponse, UserResponse,
    FirebaseLoginRequest, GoogleLoginRequest, LinkGoogleRequest, LinkAppleRequest, AppleLoginRequest,
    UpdateUserLanguagesRequest, UpdateLeitnerConfigRequest, UpdateDailyGoalRequest, UpdateProfileRequest,
    UpdatePushPreferencesRequest, RegisterDeviceTokenRequest, PushPreferencesResponse,
    RegisterSubscriptionRequest,
)
from app.services.user_service import delete_user_data, delete_user_account, delete_all_user_data_keep_account
from app.services.image_service import process_user_profile_image, save_user_image, delete_user_image_file
from app.services.oauth_verification import verify_google_id_token, verify_apple_id_token
from app.services.firebase_auth import (
    verify_firebase_id_token,
    ensure_firebase_uid_for_email_password,
    get_firebase_user_providers,
    get_apple_sub_from_firebase_user,
    get_google_sub_from_firebase_user,
)
from app.services.subscription_service import (
    is_user_subscriber,
    upsert_google_play_subscription,
    upsert_app_store_subscription,
)
from app.services.google_play_verification import (
    GooglePlayVerificationError,
    verify_google_play_subscription,
)
from app.services.apple_app_store_verification import (
    AppStoreVerificationError,
    verify_app_store_subscription,
)

router = APIRouter(prefix="/auth", tags=["auth"])


def _user_to_response(session: Session, user: User) -> UserResponse:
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


def _auth_response_for_user(session: Session, user: User, access_token: str, message: str) -> AuthResponse:
    """Build AuthResponse from User."""
    return AuthResponse(
        user=_user_to_response(session, user),
        access_token=access_token,
        message=message
    )


@router.post("/firebase", response_model=AuthResponse)
async def login_firebase(
    body: FirebaseLoginRequest,
    session: Session = Depends(get_session),
):
    """Exchange Firebase ID token for app JWT. Login or register (create user if new)."""
    try:
        claims = verify_firebase_id_token(body.id_token)
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(e),
        ) from e
    uid = claims["uid"]
    email = claims.get("email") or ""
    name = claims.get("name")
    sign_in_provider = claims.get("sign_in_provider")
    # Find existing user by Firebase UID
    user = session.exec(select(User).where(User.firebase_uid == uid)).first()
    if user:
        # User previously unlinked this provider; don't allow login with it until they link again.
        if sign_in_provider and sign_in_provider in _unlinked_firebase_providers_set(user):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail={
                    "code": "provider_disconnected",
                    "message": "This sign-in method was disconnected. Sign in with your password or another linked method, then you can link it again in Account Settings.",
                },
            )
        _ensure_firebase_provider_synced(session, user, uid, sign_in_provider)
        session.commit()
        access_token = create_access_token(data={"sub": str(user.id)})
        return _auth_response_for_user(session, user, access_token, "Login successful")

    # New user: create User and identity
    default_lang = "en"
    lang_native = (body.native_language or "").strip() or default_lang
    lang_learning = (body.learning_language or "").strip()
    native_lang_row = session.exec(select(Language).where(Language.code == lang_native)).first()
    if not native_lang_row:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid language code: {lang_native}",
        )
    if lang_learning:
        learning_lang_row = session.exec(select(Language).where(Language.code == lang_learning)).first()
        if not learning_lang_row:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid language code: {lang_learning}",
            )
    base_username = (email.split("@")[0] if email else "user").replace(".", "_")[:30] or "user"
    username = base_username
    n = 0
    while session.exec(select(User).where(User.username == username)).first():
        n += 1
        username = f"{base_username}{n}" if n > 0 else f"{base_username}_{uuid.uuid4().hex[:8]}"
    user_email = email or f"firebase_{uid}@placeholder.local"
    new_user = User(
        username=username,
        email=user_email,
        password=None,
        firebase_uid=uid,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=name or (email.split("@")[0] if email else None),
        image_url=claims.get("picture"),
        leitner_interval_start=5,
        daily_goal=10,
    )
    session.add(new_user)
    session.commit()
    session.refresh(new_user)
    session.add(UserAuthIdentity(
        user_id=new_user.id,
        provider="firebase",
        provider_user_id=uid,
        email=email or None,
    ))
    _ensure_firebase_provider_synced(session, new_user, uid, claims.get("sign_in_provider"))
    session.commit()
    access_token = create_access_token(data={"sub": str(new_user.id)})
    return _auth_response_for_user(session, new_user, access_token, "Login successful")


@router.post("/login", response_model=AuthResponse)
async def login(
    login_data: LoginRequest,
    session: Session = Depends(get_session)
):
    """Login with username/email and password."""
    # Normalize input (trim whitespace and lowercase for email comparison)
    login_input = login_data.username.strip()
    login_input_lower = login_input.lower()
    
    # Try to find user by username (case-sensitive) or email (case-insensitive)
    # Use func.lower for case-insensitive email comparison
    statement = select(User).where(
        or_(
            User.username == login_input,  # Username is case-sensitive
            func.lower(User.email) == login_input_lower  # Email is case-insensitive
        )
    )
    user = session.exec(statement).first()
    
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid username/email or password"
        )
    
    # Verify password
    if not user.verify_password(login_data.password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid username/email or password"
        )

    # Lazy Firebase migration: if user has no firebase_uid, create/link Firebase user (same email+password)
    if user.firebase_uid is None and user.email and "@" in user.email and "placeholder" not in user.email.lower():
        try:
            firebase_uid = ensure_firebase_uid_for_email_password(user.email, login_data.password)
            user.firebase_uid = firebase_uid
            session.add(user)
            existing_firebase_identity = session.exec(
                select(UserAuthIdentity).where(
                    UserAuthIdentity.user_id == user.id,
                    UserAuthIdentity.provider == "firebase",
                )
            ).first()
            if not existing_firebase_identity:
                session.add(UserAuthIdentity(
                    user_id=user.id,
                    provider="firebase",
                    provider_user_id=firebase_uid,
                    email=user.email,
                ))
            session.commit()
        except Exception:
            session.rollback()
            # Do not fail login; user can migrate on next login or via script

    # Ensure password identity exists (e.g. for users created before backfill)
    existing_password_identity = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.user_id == user.id,
            UserAuthIdentity.provider == "password",
        )
    ).first()
    if not existing_password_identity:
        session.add(UserAuthIdentity(
            user_id=user.id,
            provider="password",
            provider_user_id=str(user.id),
        ))
        session.commit()

    # Create access token
    # JWT "sub" claim must be a string, not an integer
    access_token = create_access_token(data={"sub": str(user.id)})
    
    return AuthResponse(
        user=_user_to_response(session, user),
        access_token=access_token,
        message="Login successful"
    )


@router.post("/register", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
async def register(
    register_data: RegisterRequest,
    session: Session = Depends(get_session)
):
    """Register a new user."""
    # Check if username already exists
    existing_user = session.exec(select(User).where(User.username == register_data.username)).first()
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Username already exists"
        )
    
    # Check if email already exists
    existing_email = session.exec(select(User).where(User.email == register_data.email)).first()
    if existing_email:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Email already exists"
        )
    
    # Verify that the native language exists
    native_lang = session.exec(select(Language).where(Language.code == register_data.native_language)).first()
    if not native_lang:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid language code: {register_data.native_language}"
        )
    
    # Verify learning language if provided
    learning_lang_code = register_data.learning_language or ""
    if learning_lang_code:
        learning_lang = session.exec(select(Language).where(Language.code == learning_lang_code)).first()
        if not learning_lang:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid language code: {learning_lang_code}"
            )
    
    # Create new user
    hashed_password = User.hash_password(register_data.password)
    new_user = User(
        username=register_data.username,
        email=register_data.email,
        password=hashed_password,
        lang_native=register_data.native_language,
        lang_learning=learning_lang_code,
        full_name=register_data.full_name,
        image_url=None,
        leitner_interval_start=5,
        daily_goal=10
    )
    
    session.add(new_user)
    session.commit()
    session.refresh(new_user)
    
    # Create access token
    # JWT "sub" claim must be a string, not an integer
    access_token = create_access_token(data={"sub": str(new_user.id)})
    
    # Create password identity for the new user
    session.add(UserAuthIdentity(
        user_id=new_user.id,
        provider="password",
        provider_user_id=str(new_user.id),
    ))
    session.commit()

    return _auth_response_for_user(session, new_user, access_token, "Registration successful")


@router.post("/google", response_model=AuthResponse)
async def login_google(
    body: GoogleLoginRequest,
    session: Session = Depends(get_session)
):
    """Login or register with Google ID token."""
    try:
        payload = verify_google_id_token(body.id_token)
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(e)) from e
    sub = payload.get("sub")
    email = (payload.get("email") or "").strip().lower()
    if not sub:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid Google token")
    full_name = payload.get("name") or (payload.get("email") and payload["email"].split("@")[0])

    # Find existing identity
    identity = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.provider == "google",
            UserAuthIdentity.provider_user_id == sub,
        )
    ).first()
    if identity:
        user = session.get(User, identity.user_id)
        if user:
            access_token = create_access_token(data={"sub": str(user.id)})
            return _auth_response_for_user(session, user, access_token, "Login successful")

    # This Google account isn't linked to sign-in (e.g. user unlinked it). Ask them to use password or pick another Google account.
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

    # Sign-in tab: do not register; tell user to use Sign up tab
    if body.login_only:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={
                "code": "account_not_found",
                "message": "This email is not registered. Please go to the Sign up tab to create an account.",
            },
        )

    # Resolve native and learning language (validate if provided)
    default_lang = "en"
    lang_native = (body.native_language or "").strip() or default_lang
    lang_learning = (body.learning_language or "").strip()
    native_lang_row = session.exec(select(Language).where(Language.code == lang_native)).first()
    if not native_lang_row:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid language code: {lang_native}",
        )
    if lang_learning:
        learning_lang_row = session.exec(select(Language).where(Language.code == lang_learning)).first()
        if not learning_lang_row:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid language code: {lang_learning}",
            )

    # Create new user
    base_username = (email.split("@")[0] if email else "user").replace(".", "_")[:30] or "user"
    username = base_username
    n = 0
    while session.exec(select(User).where(User.username == username)).first():
        n += 1
        username = f"{base_username}{n}" if n > 0 else f"{base_username}_{uuid.uuid4().hex[:8]}"
    user_email = email or f"google_{sub}@placeholder.local"
    new_user = User(
        username=username,
        email=user_email,
        password=None,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=full_name,
        image_url=None,
        leitner_interval_start=5,
        daily_goal=10,
    )
    session.add(new_user)
    session.commit()
    session.refresh(new_user)
    session.add(UserAuthIdentity(
        user_id=new_user.id,
        provider="google",
        provider_user_id=sub,
        email=email or None,
    ))
    session.commit()
    access_token = create_access_token(data={"sub": str(new_user.id)})
    return _auth_response_for_user(session, new_user, access_token, "Login successful")


@router.post("/apple", response_model=AuthResponse)
async def login_apple(
    body: AppleLoginRequest,
    session: Session = Depends(get_session)
):
    """Login or register with Apple ID token."""
    try:
        payload = verify_apple_id_token(body.id_token)
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(e)) from e
    sub = payload.get("sub")
    if not sub:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid Apple token")
    email_from_token = (payload.get("email") or "").strip().lower()
    email = email_from_token or (body.email and body.email.strip().lower()) or ""
    full_name = body.full_name or (email.split("@")[0] if email else None)

    # Find existing identity
    identity = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.provider == "apple",
            UserAuthIdentity.provider_user_id == sub,
        )
    ).first()
    if identity:
        user = session.get(User, identity.user_id)
        if user:
            access_token = create_access_token(data={"sub": str(user.id)})
            return _auth_response_for_user(session, user, access_token, "Login successful")

    # This Apple account isn't linked to sign-in (e.g. user unlinked it). Ask them to use password or use a different Apple ID.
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

    # Sign-in tab: do not register; tell user to use Sign up tab
    if body.login_only:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={
                "code": "account_not_found",
                "message": "This email is not registered. Please go to the Sign up tab to create an account.",
            },
        )

    # Resolve native and learning language (validate if provided)
    default_lang = "en"
    lang_native = (body.native_language or "").strip() or default_lang
    lang_learning = (body.learning_language or "").strip()
    native_lang_row = session.exec(select(Language).where(Language.code == lang_native)).first()
    if not native_lang_row:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid language code: {lang_native}",
        )
    if lang_learning:
        learning_lang_row = session.exec(select(Language).where(Language.code == lang_learning)).first()
        if not learning_lang_row:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid language code: {lang_learning}",
            )

    # Create new user
    base_username = (email.split("@")[0] if email else "apple_user").replace(".", "_")[:30] or "user"
    username = base_username
    n = 0
    while session.exec(select(User).where(User.username == username)).first():
        n += 1
        username = f"{base_username}{n}" if n > 0 else f"{base_username}_{uuid.uuid4().hex[:8]}"
    user_email = email or f"apple_{sub}@placeholder.local"
    new_user = User(
        username=username,
        email=user_email,
        password=None,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=full_name,
        image_url=None,
        leitner_interval_start=5,
        daily_goal=10,
    )
    session.add(new_user)
    session.commit()
    session.refresh(new_user)
    session.add(UserAuthIdentity(
        user_id=new_user.id,
        provider="apple",
        provider_user_id=sub,
        email=email or None,
    ))
    session.commit()
    access_token = create_access_token(data={"sub": str(new_user.id)})
    return _auth_response_for_user(session, new_user, access_token, "Login successful")


def _ensure_firebase_provider_synced(
    session: Session, user: User, firebase_uid: str, sign_in_provider: str | None
) -> None:
    """Ensure we have a UserAuthIdentity for the sign-in provider (google/apple/password) when user signed in via Firebase."""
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
    session.add(UserAuthIdentity(
        user_id=user.id,
        provider=sign_in_provider,
        provider_user_id=firebase_uid,
        email=user.email,
    ))


def _get_providers(session: Session, user: User) -> list[str]:
    """Return list of linked provider names for user (from DB only)."""
    identities = session.exec(
        select(UserAuthIdentity.provider).where(UserAuthIdentity.user_id == user.id)
    ).all()
    providers = list(identities)
    if user.password is not None and "password" not in providers:
        providers.append("password")
    return providers


def _linked_providers_response(session: Session, current_user: User) -> list[str]:
    """Same provider list as GET /linked-accounts (Firebase when firebase_uid, else DB)."""
    if current_user.firebase_uid:
        providers_after = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in providers_after:
            providers_after = list(providers_after) + ["password"]
        unlinked = _unlinked_firebase_providers_set(current_user)
        return [p for p in providers_after if p not in unlinked]
    return _get_providers(session, current_user)


def _unlinked_firebase_providers_set(user: User) -> set[str]:
    """Parse user.unlinked_firebase_providers into a set of provider names."""
    raw = (user.unlinked_firebase_providers or "").strip()
    if not raw:
        return set()
    return {p.strip() for p in raw.split(",") if p.strip()}


def _add_unlinked_firebase_provider(user: User, provider: str) -> None:
    """Add provider to user's unlinked_firebase_providers (e.g. after they unlink Google)."""
    s = _unlinked_firebase_providers_set(user)
    if provider not in s:
        s.add(provider)
        user.unlinked_firebase_providers = ",".join(sorted(s))


def _remove_unlinked_firebase_provider(user: User, provider: str) -> None:
    """Remove provider from user's unlinked_firebase_providers (e.g. after they link Google)."""
    s = _unlinked_firebase_providers_set(user)
    if provider in s:
        s.discard(provider)
        user.unlinked_firebase_providers = ",".join(sorted(s)) if s else None


@router.get("/linked-accounts")
async def get_linked_accounts(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Return list of linked auth providers for the current user (e.g. ['password', 'google']).
    When user has firebase_uid, providers are read from Firebase; we exclude any they've explicitly unlinked."""
    if current_user.firebase_uid:
        providers = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in providers:
            providers = list(providers) + ["password"]
        # Don't show providers the user disconnected (Firebase may still list them until next sign-in).
        unlinked = _unlinked_firebase_providers_set(current_user)
        providers = [p for p in providers if p not in unlinked]
        return {"providers": providers}
    return {"providers": _get_providers(session, current_user)}


@router.post("/link/google")
async def link_google(
    body: LinkGoogleRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Link Google account to the current user. Requires JWT.
    Accepts either firebase_id_token (same token used for login; no Google audience config needed)
    or id_token (Google ID token; requires GOOGLE_OAUTH_CLIENT_IDS to match)."""
    sub: str | None = None
    email: str | None = None

    if body.firebase_id_token and current_user.firebase_uid:
        # Same path as login: verify Firebase token, get Google sub from Firebase user (no Google audience check).
        try:
            claims = verify_firebase_id_token(body.firebase_id_token)
        except ValueError as e:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(e)) from e
        uid = claims.get("uid")
        if uid != current_user.firebase_uid:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Firebase token does not match the current user",
            )
        sub, email = get_google_sub_from_firebase_user(uid)
        if not sub:
            # Firebase has Google but we could not read sub (e.g. SDK quirk); still clear unlinked so UI shows linked.
            if "google" in get_firebase_user_providers(uid):
                _remove_unlinked_firebase_provider(current_user, "google")
                session.add(current_user)
                session.commit()
                if current_user.firebase_uid:
                    providers_after = get_firebase_user_providers(current_user.firebase_uid)
                    if current_user.password is not None and "password" not in providers_after:
                        providers_after = list(providers_after) + ["password"]
                    unlinked = _unlinked_firebase_providers_set(current_user)
                    providers_after = [p for p in providers_after if p not in unlinked]
                else:
                    providers_after = _get_providers(session, current_user)
                return {"message": "Google account linked", "providers": providers_after}
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Google is not linked on this Firebase user. Complete Google sign-in in the app first.",
            )
    elif body.id_token:
        try:
            payload = verify_google_id_token(body.id_token)
        except ValueError as e:
            # 400: session JWT is valid; the OAuth id_token in the body failed verification (do not use 401 — client treats 401 as session expired).
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
        sub = payload.get("sub")
        email = (payload.get("email") or "").strip().lower() or None
        if not sub:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid Google token")
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Provide either firebase_id_token (recommended) or id_token",
        )

    existing = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.provider == "google",
            UserAuthIdentity.provider_user_id == sub,
        )
    ).first()
    if existing:
        if existing.user_id != current_user.id:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This Google account is already linked to another user",
            )
        return {"message": "Google account is already linked", "providers": _get_providers(session, current_user)}

    session.add(UserAuthIdentity(
        user_id=current_user.id,
        provider="google",
        provider_user_id=sub,
        email=email,
    ))
    _remove_unlinked_firebase_provider(current_user, "google")
    session.add(current_user)
    session.commit()
    # Return same list as GET linked-accounts so UI shows linked immediately (Firebase list minus unlinked for firebase_uid).
    if current_user.firebase_uid:
        providers_after = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in providers_after:
            providers_after = list(providers_after) + ["password"]
        unlinked = _unlinked_firebase_providers_set(current_user)
        providers_after = [p for p in providers_after if p not in unlinked]
    else:
        providers_after = _get_providers(session, current_user)
    return {"message": "Google account linked", "providers": providers_after}


@router.post("/link/apple")
async def link_apple(
    body: LinkAppleRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Link Apple account to the current user. Requires JWT.
    After linking Apple on Firebase (linkWithCredential), send firebase_id_token so GET /linked-accounts matches Firebase."""
    sub: str | None = None
    email: str | None = None

    if body.firebase_id_token and current_user.firebase_uid:
        try:
            claims = verify_firebase_id_token(body.firebase_id_token)
        except ValueError as e:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
        uid = claims.get("uid")
        if uid != current_user.firebase_uid:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Firebase token does not match the current user",
            )
        sub, email = get_apple_sub_from_firebase_user(uid)
        if not sub:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Apple is not linked on this Firebase user. Complete Sign in with Apple in the app first.",
            )
    elif body.id_token:
        try:
            payload = verify_apple_id_token(body.id_token)
        except ValueError as e:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
        sub = payload.get("sub")
        email = (payload.get("email") or "").strip().lower() or (
            body.email and body.email.strip().lower()
        ) or None
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Provide id_token or firebase_id_token",
        )

    if not sub:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid Apple token")

    existing = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.provider == "apple",
            UserAuthIdentity.provider_user_id == sub,
        )
    ).first()
    if existing:
        if existing.user_id != current_user.id:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This Apple account is already linked to another user",
            )
        return {"message": "Apple account is already linked", "providers": _linked_providers_response(session, current_user)}

    session.add(UserAuthIdentity(
        user_id=current_user.id,
        provider="apple",
        provider_user_id=sub,
        email=email,
    ))
    _remove_unlinked_firebase_provider(current_user, "apple")
    session.add(current_user)
    session.commit()
    return {"message": "Apple account linked", "providers": _linked_providers_response(session, current_user)}


@router.delete("/link/{provider}")
async def unlink_provider(
    provider: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Unlink an auth provider. At least one method must remain.
    When user has firebase_uid, linked state is read from Firebase (same as GET linked-accounts)
    so the UI and unlink stay in sync. We only update the app DB here; the client must call
    Firebase Auth unlink for google/apple so Firebase state actually changes."""
    if provider not in ("password", "google", "apple", "firebase"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid provider")

    if current_user.firebase_uid:
        current_providers = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in current_providers:
            current_providers = list(current_providers) + ["password"]
    else:
        current_providers = _get_providers(session, current_user)

    if provider not in current_providers:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Provider not linked")
    if len(current_providers) <= 1:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot unlink the last sign-in method. Link another method first.",
        )

    if provider == "password":
        identity = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == current_user.id,
                UserAuthIdentity.provider == "password",
            )
        ).first()
        if identity:
            session.delete(identity)
        current_user.password = None
        session.add(current_user)
    else:
        identity = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == current_user.id,
                UserAuthIdentity.provider == provider,
            )
        ).first()
        if identity:
            session.delete(identity)
        # For firebase_uid users, provider may exist only on Firebase (no DB row); don't 404.
        # Record that this provider was unlinked so we reject Firebase login with it until they link again.
        if current_user.firebase_uid and provider in ("google", "apple"):
            _add_unlinked_firebase_provider(current_user, provider)
            session.add(current_user)

    session.commit()

    if current_user.firebase_uid:
        providers_after = get_firebase_user_providers(current_user.firebase_uid)
        if current_user.password is not None and "password" not in providers_after:
            providers_after = list(providers_after) + ["password"]
    else:
        providers_after = _get_providers(session, current_user)
    return {"message": f"{provider} unlinked", "providers": providers_after}


@router.patch("/update-languages", response_model=AuthResponse)
async def update_user_languages(
    update_data: UpdateUserLanguagesRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Update user's native and/or learning language."""
    user = current_user
    
    # Validate and update native language if provided
    if update_data.lang_native is not None:
        language = session.exec(select(Language).where(Language.code == update_data.lang_native)).first()
        if not language:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid language code: {update_data.lang_native}"
            )
        user.lang_native = update_data.lang_native
    
    # Validate and update learning language if provided
    if update_data.lang_learning is not None:
        if update_data.lang_learning:  # Only validate if not empty string
            language = session.exec(select(Language).where(Language.code == update_data.lang_learning)).first()
            if not language:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Invalid language code: {update_data.lang_learning}"
                )
        user.lang_learning = update_data.lang_learning if update_data.lang_learning else ""
    
    session.add(user)
    session.commit()
    session.refresh(user)
    
    return AuthResponse(
        user=_user_to_response(session, user),
        access_token="",  # Token not changed on update
        message="Languages updated successfully"
    )


@router.patch("/update-leitner-config", response_model=AuthResponse)
async def update_leitner_config(
    update_data: UpdateLeitnerConfigRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Update user's Leitner configuration (Fibonacci only, no bin cap)."""
    user = current_user
    
    # Validate and update interval_start if provided
    if update_data.leitner_interval_start is not None:
        if update_data.leitner_interval_start < 1 or update_data.leitner_interval_start > 24:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="leitner_interval_start must be between 1 and 24"
            )
        user.leitner_interval_start = update_data.leitner_interval_start
    
    session.add(user)
    session.commit()
    session.refresh(user)
    
    return AuthResponse(
        user=_user_to_response(session, user),
        access_token="",  # Token not changed on update
        message="Leitner configuration updated successfully"
    )


@router.post("/upload-profile-image", response_model=AuthResponse)
async def upload_profile_image(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Upload a profile image for a user.
    
    This endpoint:
    1. Accepts an image file upload
    2. Processes the image to 150x150 square format
    3. Saves the image as users/<username>.jpg
    4. Updates the user's image_url field
    5. Deletes the old image file if it exists and is different
    
    Args:
        file: The image file to upload
        current_user: The authenticated user (from JWT token)
        session: Database session
        
    Returns:
        Updated user object with new image_url
    """
    user = current_user
    
    try:
        # Read the file content
        file_content = await file.read()
        
        # Process the uploaded image (150x150 square format)
        image_bytes = process_user_profile_image(file_content)
        
        # Save image for user
        image_path = save_user_image(user.username, image_bytes)
        image_url = f"/assets/users/{user.username}.jpg"
        
        # Delete existing image file if it exists (different filename)
        if user.image_url and user.image_url != image_url:
            delete_user_image_file(user.image_url)
        
        # Update user with new image URL
        user.image_url = image_url
        session.add(user)
        session.commit()
        session.refresh(user)
        
        return AuthResponse(
            user=_user_to_response(session, user),
            access_token="",  # Token not changed on update
            message="Profile image uploaded successfully"
        )
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to upload profile image: {str(e)}"
        )


@router.patch("/update-daily-goal", response_model=AuthResponse)
async def update_daily_goal(
    update_data: UpdateDailyGoalRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Update user's daily training goal."""
    user = current_user
    
    # Validate daily_goal is one of the allowed values
    allowed_values = [5, 10, 15, 20, 30, 45, 60]
    if update_data.daily_goal not in allowed_values:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"daily_goal must be one of: {allowed_values}"
        )
    
    # Update daily_goal
    user.daily_goal = update_data.daily_goal
    
    session.add(user)
    session.commit()
    session.refresh(user)
    
    return AuthResponse(
        user=_user_to_response(session, user),
        access_token="",  # Token not changed on update
        message="Daily goal updated successfully"
    )


@router.get("/check-username")
async def check_username(
    username: str = Query(..., min_length=3, max_length=50, description="Username to check"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Check if a username is available (excluding current user's username)."""
    # If username is the same as current user's username, it's available
    if username == current_user.username:
        return {"available": True}
    
    # Check if username already exists
    existing_user = session.exec(select(User).where(User.username == username)).first()
    return {"available": existing_user is None}


@router.patch("/update-profile", response_model=AuthResponse)
async def update_profile(
    update_data: UpdateProfileRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Update user's profile information (username, email, password, full_name)."""
    user = current_user
    
    # Validate password update if password is provided
    if update_data.password is not None:
        if user.password is not None:
            # User has password: require current password
            if not update_data.current_password:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Current password is required when updating password"
                )
            if not user.verify_password(update_data.current_password):
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Current password is incorrect"
                )
        # Hash and update password (works for both set and change)
        user.password = User.hash_password(update_data.password)
        # Ensure password identity exists (e.g. when OAuth-only user sets password)
        existing_pw_identity = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == user.id,
                UserAuthIdentity.provider == "password",
            )
        ).first()
        if not existing_pw_identity:
            session.add(UserAuthIdentity(
                user_id=user.id,
                provider="password",
                provider_user_id=str(user.id),
            ))
    
    # Validate and update username if provided
    if update_data.username is not None:
        # Check if username is different from current
        if update_data.username != user.username:
            # Check if username already exists
            existing_user = session.exec(select(User).where(User.username == update_data.username)).first()
            if existing_user:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Username already exists"
                )
            user.username = update_data.username
    
    # Validate and update email if provided
    if update_data.email is not None:
        # Check if email is different from current
        if update_data.email.lower() != user.email.lower():
            # Check if email already exists (case-insensitive)
            existing_email = session.exec(
                select(User).where(func.lower(User.email) == update_data.email.lower())
            ).first()
            if existing_email:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Email already exists"
                )
            user.email = update_data.email
    
    # Update full_name if provided
    if update_data.full_name is not None:
        user.full_name = update_data.full_name

    # Update timezone if provided (IANA e.g. Europe/Brussels, or "offset:MINUTES" from device)
    if update_data.timezone is not None:
        tz_val = update_data.timezone.strip() if update_data.timezone.strip() else None
        if tz_val:
            if tz_val.startswith("offset:"):
                try:
                    offset_minutes = int(tz_val.split(":", 1)[1])
                    if not -720 <= offset_minutes <= 720:
                        raise ValueError("Offset out of range")
                    user.timezone = tz_val
                except (ValueError, IndexError):
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail='Invalid timezone. Use IANA (e.g. Europe/Brussels) or "offset:MINUTES".',
                    ) from None
            else:
                try:
                    from zoneinfo import ZoneInfo
                    ZoneInfo(tz_val)  # validate
                    user.timezone = tz_val
                except Exception:
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="Invalid timezone. Use IANA name (e.g. Europe/Brussels).",
                    ) from None
        else:
            user.timezone = None

    session.add(user)
    session.commit()
    session.refresh(user)
    
    return AuthResponse(
        user=_user_to_response(session, user),
        access_token="",  # Token not changed on update
        message="Profile updated successfully"
    )


@router.get("/push-preferences", response_model=PushPreferencesResponse)
async def get_push_preferences(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get current user's push notification preferences."""
    session.refresh(current_user)  # ensure we have latest from DB
    return PushPreferencesResponse(
        push_card_creation_enabled=current_user.push_card_creation_enabled,
        push_cards_due_enabled=current_user.push_cards_due_enabled,
        push_daily_reminder_enabled=current_user.push_daily_reminder_enabled,
        push_trophy_enabled=current_user.push_trophy_enabled,
        push_sharing_enabled=current_user.push_sharing_enabled,
        push_friend_requests_enabled=getattr(current_user, "push_friend_requests_enabled", True),
        daily_reminder_minutes=current_user.daily_reminder_minutes,
    )


@router.patch("/push-preferences", response_model=AuthResponse)
async def update_push_preferences(
    update_data: UpdatePushPreferencesRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update current user's push notification preferences."""
    user = current_user
    if update_data.push_card_creation_enabled is not None:
        user.push_card_creation_enabled = update_data.push_card_creation_enabled
    if update_data.push_cards_due_enabled is not None:
        user.push_cards_due_enabled = update_data.push_cards_due_enabled
    if update_data.push_daily_reminder_enabled is not None:
        user.push_daily_reminder_enabled = update_data.push_daily_reminder_enabled
    if update_data.push_trophy_enabled is not None:
        user.push_trophy_enabled = update_data.push_trophy_enabled
    if update_data.push_sharing_enabled is not None:
        user.push_sharing_enabled = update_data.push_sharing_enabled
    if update_data.push_friend_requests_enabled is not None:
        user.push_friend_requests_enabled = update_data.push_friend_requests_enabled
    if update_data.daily_reminder_minutes is not None:
        user.daily_reminder_minutes = update_data.daily_reminder_minutes
    session.add(user)
    session.commit()
    session.refresh(user)
    return AuthResponse(
        user=_user_to_response(session, user),
        access_token="",
        message="Push preferences updated",
    )


@router.post("/subscription", response_model=AuthResponse)
async def register_subscription(
    body: RegisterSubscriptionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Register a store subscription and update subscription table after server-side store verification."""
    if body.store == "google_play":
        try:
            info = verify_google_play_subscription(
                purchase_token=body.purchase_token,
                package_name=None,  # use settings
            )
        except GooglePlayVerificationError as e:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(e),
            ) from e
        # Use product_id from our request (app sends e.g. premium); optionally could use info.product_id from Google
        product_id = (body.product_id or "").strip() or (info.product_id or "premium")
        upsert_google_play_subscription(
            session,
            user_id=current_user.id,
            purchase_token=body.purchase_token,
            product_id=product_id,
            expires_at_utc=info.expires_at_utc,
            status=info.status,
        )
    elif body.store == "app_store":
        try:
            info = verify_app_store_subscription(
                purchase_token=body.purchase_token,
                expected_product_id=(body.product_id or "").strip() or None,
            )
        except AppStoreVerificationError as e:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(e),
            ) from e
        product_id = (body.product_id or "").strip() or (info.product_id or "premium")
        transaction_id = (info.original_transaction_id or "").strip() or body.purchase_token
        upsert_app_store_subscription(
            session,
            user_id=current_user.id,
            original_transaction_id=transaction_id,
            product_id=product_id,
            expires_at_utc=info.expires_at_utc,
            status=info.status,
        )
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported store: {body.store}",
        )
    session.commit()
    session.refresh(current_user)
    return AuthResponse(
        user=_user_to_response(session, current_user),
        access_token="",
        message="Subscription registered",
    )


@router.post("/device-token", status_code=status.HTTP_204_NO_CONTENT)
async def register_device_token(
    body: RegisterDeviceTokenRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Register or refresh FCM (or other) device token for push notifications."""
    now = datetime.utcnow()
    existing = session.exec(
        select(UserDeviceToken).where(UserDeviceToken.token == body.token)
    ).first()
    if existing:
        if existing.user_id != current_user.id:
            # Token moved to another user (e.g. reinstall / new account on same device)
            existing.user_id = current_user.id
            existing.last_used_at = now
            session.add(existing)
        else:
            existing.last_used_at = now
            existing.platform = body.platform
            session.add(existing)
    else:
        session.add(UserDeviceToken(
            user_id=current_user.id,
            token=body.token,
            platform=body.platform,
            last_used_at=now,
        ))
    session.commit()
    return None


@router.delete("/delete-user-data")
async def delete_user_data_endpoint(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Delete all exercises, user_lemma_script rows, and lessons for a user.
    
    This endpoint permanently deletes:
    - All exercises associated with the user's user_lemma_script rows
    - All user_lemma_script rows for the user
    - All lessons for the user
    
    Args:
        current_user: The authenticated user
        session: Database session
        
    Returns:
        Dict with success status and deletion counts
    """
    try:
        result = delete_user_data(session, current_user.id)
        return {
            "success": True,
            "message": "User data deleted successfully",
            "exercises_deleted": result["exercises_deleted"],
            "user_lemma_scripts_deleted": result["user_lemma_scripts_deleted"],
            "user_lemmas_deleted": result["user_lemma_scripts_deleted"],
            "lessons_deleted": result["lessons_deleted"]
        }
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(e)
        ) from e
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete user data: {str(e)}"
        ) from e


@router.delete("/all-data", status_code=status.HTTP_204_NO_CONTENT)
async def delete_all_data_keep_account(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Delete all data owned by or tied to the current user but keep the account.
    Removes exercises, user_lemma_script rows, lessons, notifications, concept creation logs,
    all concepts owned by the user, topics only owned by the user, profile picture and name.
    """
    try:
        delete_all_user_data_keep_account(session, current_user.id)
        return None
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(e),
        ) from e
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete all data: {str(e)}",
        ) from e


@router.delete("/account", status_code=status.HTTP_204_NO_CONTENT)
async def delete_account(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Permanently delete the current user's account and all data owned by them.
    Does not delete shared resources (e.g. topics, other users' cards).
    """
    try:
        delete_user_account(session, current_user.id)
        return None
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(e),
        ) from e
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete account: {str(e)}",
        ) from e

