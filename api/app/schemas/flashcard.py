"""
Flashcard schemas.
"""
from pydantic import BaseModel, Field
from typing import List


class FlashcardExportRequest(BaseModel):
    """Request schema for flashcard PDF export. A7 cards, fixed content: flag, image, phrase, IPA, description."""
    concept_ids: List[int] = Field(..., description="List of concept IDs to export")
    languages_front: List[str] = Field(..., description="Language code(s) for front side (native); first is used")
    languages_back: List[str] = Field(..., description="Language code(s) for back side (learning); first is used")
    arrange_for_a4: bool = Field(False, description="If true, arrange 8 A7 cards per A4 sheet (landscape), backs aligned for double-sided printing")
    include_title_card: bool = Field(False, description="If true, add a title card (first 6–24 images in a grid); requires at least 6 cards")
