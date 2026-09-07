"""Auth account-linking endpoints."""

from fastapi import APIRouter, Depends
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.auth import LinkAppleRequest, LinkGoogleRequest
from app.schemas.common import LinkedAccountsMessageResponse, LinkedAccountsResponse
from app.services.auth_service import linking

router = APIRouter(prefix="/auth", tags=["auth"])


@router.get("/linked-accounts", response_model=LinkedAccountsResponse)
async def get_linked_accounts(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Return linked auth providers for the current user."""
    return linking.get_linked_accounts(session, current_user)


@router.post("/link/google", response_model=LinkedAccountsMessageResponse)
async def link_google(
    body: LinkGoogleRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Link Google account to the current user."""
    return linking.link_google(session, current_user, body)


@router.post("/link/apple", response_model=LinkedAccountsMessageResponse)
async def link_apple(
    body: LinkAppleRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Link Apple account to the current user."""
    return linking.link_apple(session, current_user, body)


@router.delete("/link/{provider}", response_model=LinkedAccountsMessageResponse)
async def unlink_provider(
    provider: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Unlink an auth provider. At least one method must remain."""
    return linking.unlink_provider(session, current_user, provider)
