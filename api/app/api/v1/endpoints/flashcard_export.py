"""
Flashcard export endpoint.
Exports PDF via headless Chromium print-to-PDF (vector text). Falls back to WeasyPrint or HTML if unavailable.
Free users: 1 export per week; subscribers: unlimited.
"""
import logging

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import Response
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Concept, Lemma, User
from app.schemas.flashcard import ExportQuotaResponse, FlashcardExportRequest
from app.services.subscription_service import is_user_subscriber
from app.services.concept_service import (
    get_weekly_export_count,
    get_weekly_export_limit,
    log_flashcard_export,
    user_this_week_utc_range,
)
from app.services.filter_service_visibility import concept_dictionary_visible_for_user
from app.services.flashcard_html_export_service import build_sides, export_flashcards

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/flashcard-export", tags=["flashcard-export"])


@router.get("/quota", response_model=ExportQuotaResponse)
async def get_export_quota(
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


@router.post("/pdf")
async def export_flashcards_pdf(
    request: FlashcardExportRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Export flashcards. Uses HTML/CSS for styling.
    Returns PDF (print-to-PDF for vector text, or WeasyPrint fallback), or HTML if no PDF path is available.
    Free users: 1 export per week; subscribers and admins: unlimited.
    """
    if not request.concept_ids:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="concept_ids cannot be empty",
        )
    if not request.languages_front:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="languages_front cannot be empty",
        )
    if not request.languages_back:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="languages_back cannot be empty",
        )

    # Free users: enforce weekly export quota (1 per week)
    if not is_user_subscriber(session, current_user.id) and not getattr(
        current_user, "is_admin", False
    ):
        exported = get_weekly_export_count(
            session, current_user.id, timezone_str=current_user.timezone
        )
        limit = get_weekly_export_limit(False)
        if limit is not None and exported >= limit:
            _, end_naive = user_this_week_utc_range(current_user.timezone)
            resets_at_str = end_naive.isoformat() + "Z"
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Weekly export limit reached ({limit} per week). Resets at {resets_at_str}.",
            )
        log_flashcard_export(session, current_user.id)
        session.commit()

    language_front = request.languages_front[0]
    language_back = request.languages_back[0]

    concepts: list[tuple[Concept, list[Lemma]]] = []
    for concept_id in request.concept_ids:
        concept = session.exec(
            select(Concept).where(
                Concept.id == concept_id,
                concept_dictionary_visible_for_user(current_user.id),
            )
        ).first()
        if not concept:
            logger.warning(
                "Concept %d not found or not visible to user %s, skipping",
                concept_id,
                current_user.id,
            )
            continue
        statement = select(Lemma).where(Lemma.concept_id == concept_id)
        lemmas = list(session.exec(statement).all())
        concepts.append((concept, lemmas))

    if not concepts:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No valid concepts found",
        )

    logger.info(
        "Exporting %d concepts (front=%s, back=%s)",
        len(concepts),
        language_front,
        language_back,
    )

    sides = build_sides(
        session,
        concepts,
        language_front,
        language_back,
        learning_script_codes=request.learning_script_codes,
    )
    if not sides:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No card sides could be built (missing lemmas for front/back languages)",
        )

    try:
        body_bytes, media_type, filename = await export_flashcards(
            sides,
            arrange_for_a4=request.arrange_for_a4,
            include_title_card=request.include_title_card,
        )
    except Exception as e:
        logger.exception("Export failed: %s", e)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Export failed",
        ) from e

    return Response(
        content=body_bytes,
        media_type=media_type,
        headers={"Content-Disposition": f"attachment; filename={filename}"},
    )
