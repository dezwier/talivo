"""
Flashcard export quota. Free users: 1 export per week; subscribers: unlimited.
The exports themselves are `/flashcard-exports`.
"""
from fastapi import APIRouter, Depends
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.flashcard import ExportQuotaResponse
from app.services.concept_service import (
    get_weekly_export_count,
    get_weekly_export_limit,
    user_this_week_utc_range,
)
from app.services.subscription_service import is_user_subscriber

router = APIRouter(prefix="/flashcard-export", tags=["flashcard-export"])


@router.get("/quota", response_model=ExportQuotaResponse)
def get_export_quota(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Get weekly flashcard export quota. Subscribers and admins get unlimited
    (limit/remaining_this_week/resets_at null).
    """
    if is_user_subscriber(session, current_user.id) or getattr(
        current_user, "is_admin", False
    ):
        return ExportQuotaResponse(
            exported_this_week=0,
            limit=None,
            remaining_this_week=None,
            resets_at=None,
        )
    exported = get_weekly_export_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    limit = get_weekly_export_limit(False)
    assert limit is not None
    start_naive, end_naive = user_this_week_utc_range(current_user.timezone)
    resets_at = end_naive.isoformat() + "Z"
    return ExportQuotaResponse(
        exported_this_week=exported,
        limit=limit,
        remaining_this_week=max(0, limit - exported),
        resets_at=resets_at,
    )


