"""The admin's Course tab: the theory cards' coverage per pair and level. Its generate buttons are
the admin cron runs (``admin_cards``), job types ``course_catalog`` and ``theory_cards``."""

from fastapi import APIRouter, Depends
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_admin_user
from app.models.models import User
from app.schemas.course import CourseOverviewResponse
from app.services.admin_cards.filters import language_names
from app.services.ai_model_service import current_model
from app.services.course_service.queue import course_coverage

router = APIRouter(prefix="/admin/course", tags=["admin"])


@router.get("/overview", response_model=CourseOverviewResponse)
def admin_course_overview(
    _admin: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
) -> CourseOverviewResponse:
    """Per pair and CEFR level of its latest catalog generation: cards by state and model, learners,
    speakers; and the language names."""
    return CourseOverviewResponse(
        rows=course_coverage(session), text_model=current_model("text"), language_names=language_names(session),
    )
