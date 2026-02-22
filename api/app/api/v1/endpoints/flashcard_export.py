"""
Flashcard export endpoint.
Exports PDF via headless Chromium print-to-PDF (vector text). Falls back to WeasyPrint or HTML if unavailable.
"""
import logging

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import Response
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Concept, Lemma, User
from app.schemas.flashcard import FlashcardExportRequest
from app.services.flashcard_html_export_service import build_sides, export_flashcards

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/flashcard-export", tags=["flashcard-export"])


@router.post("/pdf")
async def export_flashcards_pdf(
    request: FlashcardExportRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Export flashcards. Uses HTML/CSS for styling.
    Returns PDF (print-to-PDF for vector text, or WeasyPrint fallback), or HTML if no PDF path is available.
    Subscribers only.
    """
    if not current_user.is_subscriber:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Subscription required",
        )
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

    language_front = request.languages_front[0]
    language_back = request.languages_back[0]

    concepts: list[tuple[Concept, list[Lemma]]] = []
    for concept_id in request.concept_ids:
        concept = session.get(Concept, concept_id)
        if not concept:
            logger.warning("Concept %d not found, skipping", concept_id)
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

    sides = build_sides(concepts, language_front, language_back)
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
