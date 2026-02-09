"""
Flashcard PDF export endpoint.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import Response
from sqlmodel import Session, select
from io import BytesIO
from reportlab.pdfgen import canvas

from app.core.database import get_session
from app.models.models import Concept, Lemma, Topic
from app.schemas.flashcard import FlashcardExportRequest
import logging

from app.services.flashcard_pdf_layout_service import generate_pdf, get_page_format

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/flashcard-export", tags=["flashcard-export"])


@router.post("/pdf")
async def export_flashcards_pdf(
    request: FlashcardExportRequest,
    session: Session = Depends(get_session)
):
    """
    Export flashcards as PDF.
    Each concept gets front and back sides on separate pages.
    Page format is determined by the 'layout' parameter ('a4', 'a5', 'a6', or 'a7').
    """
    if not request.concept_ids:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="concept_ids cannot be empty"
        )
    
    # Validate languages are provided if any text-related fields are enabled
    if (request.include_text_front or request.include_ipa_front or request.include_description_front) and not request.languages_front:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="languages_front cannot be empty when text, IPA, or description is enabled on front side"
        )
    
    if (request.include_text_back or request.include_ipa_back or request.include_description_back) and not request.languages_back:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="languages_back cannot be empty when text, IPA, or description is enabled on back side"
        )
    
    
    # Fetch all concepts with their lemmas and topics
    concepts = []
    for concept_id in request.concept_ids:
        concept = session.get(Concept, concept_id)
        if not concept:
            logger.warning("Concept %d not found, skipping", concept_id)
            continue
        
        # Get ALL lemmas for this concept (no limit, no pagination - we need every single one)
        # Explicitly avoid any limits by using .all() which returns all results
        statement = select(Lemma).where(Lemma.concept_id == concept_id)
        # Execute without any offset/limit to ensure we get all results
        lemmas = list(session.exec(statement).all())
        logger.info("Loaded %d lemmas for concept %d (IDs: %s)", 
                   len(lemmas), concept_id, 
                   [l.id for l in lemmas[:10]] + (["..."] if len(lemmas) > 10 else []))
        
        # Get topic if available (use first topic from ConceptTopic)
        topic = None
        from app.models.concept_topic import ConceptTopic
        concept_topic = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept.id).limit(1)
        ).first()
        if concept_topic:
            topic = session.get(Topic, concept_topic.topic_id)
        
        concepts.append((concept, lemmas, topic))
    
    if not concepts:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No valid concepts found"
        )
    
    logger.info("Exporting %d concepts to PDF with format: %s", len(concepts), request.layout)
    
    # Get page format from layout string
    pagesize = get_page_format(request.layout)
    
    buffer = BytesIO()
    c = canvas.Canvas(buffer, pagesize=pagesize)
    total_cards_drawn = generate_pdf(
        c=c,
        concepts=concepts,
        languages_front=request.languages_front,
        languages_back=request.languages_back,
        include_image_front=request.include_image_front,
        include_text_front=request.include_text_front,
        include_ipa_front=request.include_ipa_front,
        include_description_front=request.include_description_front,
        include_image_back=request.include_image_back,
        include_text_back=request.include_text_back,
        include_ipa_back=request.include_ipa_back,
        include_description_back=request.include_description_back,
        page_format=pagesize,
    )
    logger.info("Total cards drawn: %d", total_cards_drawn)
    
    # Save PDF
    c.save()
    buffer.seek(0)
    
    # Return PDF as response
    return Response(
        content=buffer.getvalue(),
        media_type="application/pdf",
        headers={
            "Content-Disposition": "attachment; filename=flashcards.pdf"
        }
    )
