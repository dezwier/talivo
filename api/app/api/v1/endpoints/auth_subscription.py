"""POST /auth/subscription: verify a store purchase and save it (shared lfd-premium)."""

from app.core.analytics import analytics
from app.core.database import get_session
from app.core.security import get_current_user
from app.schemas.auth import AuthResponse, RegisterSubscriptionRequest
from app.services.auth_service import user_to_response
from app.services.subscription_service import store_config, subscriptions


def _respond(session, user) -> AuthResponse:
    analytics.track(user.id, "subscription_registered")
    return AuthResponse(user=user_to_response(session, user), access_token="", message="Subscription registered")


router = subscriptions.router(
    config=store_config(),
    current_user=get_current_user,
    get_session=get_session,
    body_model=RegisterSubscriptionRequest,
    response_model=AuthResponse,
    respond=lambda session, user: _respond(session, user),
)
