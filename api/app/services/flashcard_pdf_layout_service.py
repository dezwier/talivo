"""
PDF layout service for flashcard export.
Contains functions for generating PDF layouts (one card per page).
"""
import logging
from typing import List, Tuple
from reportlab.lib.pagesizes import A4, A5, A6, A8
from reportlab.lib.colors import HexColor
from reportlab.pdfgen import canvas

from app.models.models import Concept, Lemma, Topic
from app.services.flashcard_pdf_draw_service import draw_card_side

logger = logging.getLogger(__name__)


def get_page_format(format_str: str) -> Tuple[float, float]:
    """Map format string to reportlab page size tuple.
    
    Args:
        format_str: Format string ('a4', 'a5', 'a6', etc.)
    
    Returns:
        Tuple of (width, height) in points
    """
    format_lower = format_str.lower()
    format_map = {
        'a4': A4,
        'a5': A5,
        'a6': A6,
        'a8': A8,
    }
    return format_map.get(format_lower, A6)  # Default to A6 if unknown


def generate_pdf(
    c: canvas.Canvas,
    concepts: List[Tuple[Concept, List[Lemma], Topic]],
    languages_front: List[str],
    languages_back: List[str],
    include_image_front: bool,
    include_text_front: bool,
    include_ipa_front: bool,
    include_description_front: bool,
    include_image_back: bool,
    include_text_back: bool,
    include_ipa_back: bool,
    include_description_back: bool,
    page_format: Tuple[float, float] = A6,
) -> int:
    """
    Generate PDF with one card per page, alternating front and back.
    Each concept gets a front page followed by a back page.
    Creates 1 PDF page for the given format.
    
    Args:
        c: Canvas to draw on (should be initialized with the specified pagesize)
        concepts: List of tuples (concept, lemmas, topic)
        languages_front: Language codes for front side
        languages_back: Language codes for back side
        include_image_front: Whether to include image on front side
        include_text_front: Whether to include text (title/term) on front side
        include_ipa_front: Whether to include IPA on front side
        include_description_front: Whether to include description on front side
        include_image_back: Whether to include image on back side
        include_text_back: Whether to include text (title/term) on back side
        include_ipa_back: Whether to include IPA on back side
        include_description_back: Whether to include description on back side
        page_format: Page format tuple (width, height) from reportlab.lib.pagesizes (default: A6)
    
    Returns:
        Total number of cards drawn
    """
    # Page dimensions from format parameter
    page_width, page_height = page_format
    total_cards_drawn = 0
    
    # Process each concept: front page, then back page
    for concept_idx, (concept, lemmas, topic) in enumerate(concepts):
        # Front page
        if concept_idx > 0:
            c.showPage()
        
        c.setFillColor(HexColor("#FFFFFF"))
        c.rect(0, 0, page_width, page_height, fill=1, stroke=0)
        
        logger.debug("Drawing front of concept %d", concept.id)

        draw_card_side(
            c, concept, lemmas, languages_front, topic,
            offset_x=0, offset_y=0,
            include_image=include_image_front,
            include_title=include_text_front,
            include_ipa=include_ipa_front,
            include_description=include_description_front,
            page_size=page_format,
        )
        total_cards_drawn += 1

        # Back page
        c.showPage()
        c.setFillColor(HexColor("#FFFFFF"))
        c.rect(0, 0, page_width, page_height, fill=1, stroke=0)

        logger.debug("Drawing back of concept %d", concept.id)

        draw_card_side(
            c, concept, lemmas, languages_back, topic,
            offset_x=0, offset_y=0,
            include_image=include_image_back,
            include_title=include_text_back,
            include_ipa=include_ipa_back,
            include_description=include_description_back,
            page_size=page_format,
        )
    
    logger.info("Finished exporting: %d cards drawn from %d concepts", total_cards_drawn, len(concepts))
    return total_cards_drawn

