"""Account lifecycle, as in the shared account spec (learnfromdata shared/account/SPEC.md)."""

from fastapi import APIRouter, Depends, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.services.auth_service import profile

router = APIRouter(prefix="/account", tags=["account"])


@router.delete("/data", status_code=status.HTTP_204_NO_CONTENT)
async def delete_data(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete everything the user made or learned; keep the account and sign-in."""
    profile.delete_all_data_keep_account(session, current_user.id)
    return None


@router.delete("", status_code=status.HTTP_204_NO_CONTENT)
async def delete_account(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete the account, its data and the Firebase user."""
    profile.delete_account(session, current_user.id)
    return None
