"""CEFR progress track endpoints (vocabulary, theory, communication)."""

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.cefr_progress import CefrProgressResponse
from app.services.cefr_progress_service import build_cefr_progress_response

router = APIRouter(prefix="/cefr-progress", tags=["cefr-progress"])


@router.get("", response_model=CefrProgressResponse)
def get_cefr_progress(
    language_code: str | None = Query(
        default=None,
        description="Learning language; defaults to the user's learning language",
    ),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """The three CEFR tracks for the current user and one learning language."""
    code = (language_code or current_user.lang_learning or "").strip().lower()
    return build_cefr_progress_response(
        session, user_id=current_user.id, language_code=code
    )


@router.get("/public/{user_id}", response_model=CefrProgressResponse)
def get_public_cefr_progress(
    user_id: int,
    session: Session = Depends(get_session),
):
    """Another user's tracks for their learning language (community profile)."""
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found",
        )
    return build_cefr_progress_response(
        session,
        user_id=user_id,
        language_code=(user.lang_learning or "").strip().lower(),
    )
