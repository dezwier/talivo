"""
Security utilities for JWT authentication.
"""
import hmac
from datetime import datetime, timedelta, timezone
from typing import Optional
import jwt
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import get_session
from app.models.models import User

# HTTP Bearer token scheme. auto_error is off so the admin gateway key can stand in for it;
# without either, the same 401 "Not authenticated" as HTTPBearer's own is raised below.
security = HTTPBearer(auto_error=False)

ADMIN_GATEWAY_HEADER = "X-Admin-Gateway-Key"


def _not_authenticated() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Not authenticated",
        headers={"WWW-Authenticate": "Bearer"},
    )


def gateway_admin_user(request: Request, session: Session) -> Optional[User]:
    """The admin the gateway acts as, when the request carries the gateway key.

    Returns None when the request has no gateway key header. A wrong key, a disabled gateway, or a
    configured user that is missing or not an admin is refused (401), never treated as anonymous.
    """
    sent = request.headers.get(ADMIN_GATEWAY_HEADER)
    if sent is None:
        return None
    key = settings.admin_gateway_key
    email = settings.admin_gateway_user_email.strip().lower()
    refused = HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid gateway key")
    if not key or not email or not hmac.compare_digest(sent.encode(), key.encode()):
        raise refused
    user = session.exec(select(User).where(User.email == email)).first()
    if user is None or not getattr(user, "is_admin", False):
        raise refused
    return user


def create_access_token(data: dict, expires_delta: Optional[timedelta] = None) -> str:
    """
    Create a JWT access token.
    
    Args:
        data: Dictionary containing user data (typically user_id)
        expires_delta: Optional expiration time delta. If not provided, uses default from settings.
    
    Returns:
        Encoded JWT token string
    """
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.now(timezone.utc) + expires_delta
    else:
        expire = datetime.now(timezone.utc) + timedelta(minutes=settings.access_token_expire_minutes)
    
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, settings.secret_key, algorithm=settings.algorithm)
    return encoded_jwt


def verify_token(token: str) -> Optional[dict]:
    """
    Verify and decode a JWT token.
    
    Args:
        token: JWT token string
    
    Returns:
        Decoded token payload if valid, None otherwise
    """
    try:
        payload = jwt.decode(token, settings.secret_key, algorithms=[settings.algorithm])
        return payload
    except jwt.PyJWTError as e:
        # Failed verification is expected on stale or tampered tokens; log at WARN
        # without exposing token bytes (previews can leak in shared log sinks).
        import logging
        logging.getLogger(__name__).warning(
            "JWT verification failed: %s: %s", type(e).__name__, e
        )
        return None


async def get_current_user(
    request: Request,
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(security),
    session: Session = Depends(get_session)
) -> User:
    """
    Dependency to get the current authenticated user from JWT token.
    
    Args:
        credentials: HTTP Bearer token credentials from request header
        session: Database session
    
    Returns:
        User object if authentication is successful
    
    Raises:
        HTTPException: If token is invalid or user not found
    """
    gateway_user = gateway_admin_user(request, session)
    if gateway_user is not None:
        return gateway_user
    if credentials is None:
        raise _not_authenticated()
    token = credentials.credentials
    payload = verify_token(token)
    
    if payload is None:
        # verify_token already logs the underlying jwt error at WARN.
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )
    
    # JWT "sub" claim is stored as string, convert to int
    user_id_str = payload.get("sub")
    if user_id_str is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )
    
    try:
        user_id = int(user_id_str)
    except (ValueError, TypeError):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )
    
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User not found",
            headers={"WWW-Authenticate": "Bearer"},
        )
    
    return user


async def get_current_user_optional(
    request: Request,
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(HTTPBearer(auto_error=False)),
    session: Session = Depends(get_session)
) -> Optional[User]:
    """
    Optional dependency to get the current authenticated user.
    Returns None if no token is provided (for endpoints that work with or without auth).
    
    Args:
        credentials: HTTP Bearer token credentials (optional)
        session: Database session
    
    Returns:
        User object if authenticated, None otherwise
    """
    gateway_user = gateway_admin_user(request, session)
    if gateway_user is not None:
        return gateway_user
    if credentials is None:
        return None
    
    token = credentials.credentials
    payload = verify_token(token)
    
    if payload is None:
        return None
    
    # JWT "sub" claim is stored as string, convert to int
    user_id_str = payload.get("sub")
    if user_id_str is None:
        return None
    
    try:
        user_id = int(user_id_str)
    except (ValueError, TypeError):
        return None
    
    user = session.get(User, user_id)
    return user


async def get_current_admin_user(
    current_user: User = Depends(get_current_user),
) -> User:
    """Dependency that requires the current user to be an admin. Raises 403 if not."""
    if not getattr(current_user, "is_admin", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin only",
        )
    return current_user

