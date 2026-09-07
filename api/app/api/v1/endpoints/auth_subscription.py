"""Auth subscription endpoints."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session

from app.services.auth_service import user_to_response
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.auth import AuthResponse, RegisterSubscriptionRequest
from app.services.subscription_service.apple import AppStoreVerificationError, verify_app_store_subscription
from app.services.subscription_service.google_play import GooglePlayVerificationError, verify_google_play_subscription
from app.services.subscription_service.service import (
    upsert_app_store_subscription,
    upsert_google_play_subscription,
)

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/subscription", response_model=AuthResponse)
async def register_subscription(
    body: RegisterSubscriptionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Register subscription and upsert subscription record after store verification."""
    # Only an explicit new purchase may undo admin revoke. Restore and older
    # clients omit/true this flag so TestFlight relaunch cannot re-grant Premium.
    clear_revoke = body.is_restore is False
    if body.store == "google_play":
        try:
            info = verify_google_play_subscription(
                purchase_token=body.purchase_token,
                package_name=None,
            )
        except GooglePlayVerificationError as error:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(error)) from error
        product_id = (body.product_id or "").strip() or (info.product_id or "premium")
        upsert_google_play_subscription(
            session,
            user_id=current_user.id,
            purchase_token=body.purchase_token,
            product_id=product_id,
            expires_at_utc=info.expires_at_utc,
            status=info.status,
            clear_revoke=clear_revoke,
        )
    elif body.store == "app_store":
        try:
            info = verify_app_store_subscription(
                purchase_token=body.purchase_token,
                expected_product_id=(body.product_id or "").strip() or None,
            )
        except AppStoreVerificationError as error:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(error)) from error
        product_id = (body.product_id or "").strip() or (info.product_id or "premium")
        transaction_id = (info.original_transaction_id or "").strip() or body.purchase_token
        upsert_app_store_subscription(
            session,
            user_id=current_user.id,
            original_transaction_id=transaction_id,
            product_id=product_id,
            expires_at_utc=info.expires_at_utc,
            status=info.status,
            clear_revoke=clear_revoke,
        )
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported store: {body.store}",
        )

    session.commit()
    session.refresh(current_user)
    return AuthResponse(
        user=user_to_response(session, current_user),
        access_token="",
        message="Subscription registered",
    )
