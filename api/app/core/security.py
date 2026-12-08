"""The app's JWT and the signed-in user (shared lfd-account ``AppTokens`` and ``UserAuth``).

The admin gateway (private.learnfromdata.ai) may act as an admin with its key instead of a token.
"""
import hmac
from typing import Optional

from fastapi import HTTPException, Request, status
from lfd_account import AppTokens, UserAuth
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import get_session
from app.models.models import User

ADMIN_GATEWAY_HEADER = "X-Admin-Gateway-Key"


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


tokens = AppTokens(settings, log_failures=True)
create_access_token = tokens.create
verify_token = tokens.verify

_auth = UserAuth(tokens, User, get_session, gateway=gateway_admin_user)
get_current_user = _auth.current_user
get_current_user_optional = _auth.optional_user
get_current_admin_user = _auth.admin_user
