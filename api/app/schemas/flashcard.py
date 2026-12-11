"""
Flashcard schemas.
"""
from typing import List, Optional

from pydantic import BaseModel, Field


class ExportQuotaResponse(BaseModel):
    """Weekly export quota. For subscribers, limit/remaining_this_week/resets_at are null (unlimited)."""
    exported_this_week: int = Field(..., description="Exports performed this week")
    limit: Optional[int] = Field(None, description="Max exports per week (null = unlimited)")
    remaining_this_week: Optional[int] = Field(None, description="Remaining exports this week (null = unlimited)")
    resets_at: Optional[str] = Field(None, description="ISO datetime when quota resets (null = unlimited)")


class FlashcardExportRequest(BaseModel):
    """Request schema for flashcard PDF export. A7 cards laid out like the app card: photo, flag + phrase, IPA, description, example sentence. One card per page has 3 mm bleed (80×111 mm)."""
    concept_ids: List[int] = Field(..., description="List of concept IDs to export")
    languages_front: List[str] = Field(..., description="Language code(s) for front side (native); first is used")
    languages_back: List[str] = Field(..., description="Language code(s) for back side (learning); first is used")
    arrange_for_a4: bool = Field(False, description="If true, arrange 8 A7 cards per A4 sheet (landscape), backs aligned for double-sided printing")
    include_title_card: bool = Field(False, description="If true, add a title card (first 6–24 images in a grid); requires at least 6 cards")
    learning_script_codes: Optional[List[str]] = Field(
        None,
        description="Optional script codes for the learning (front) language; restricts multi-script phrase lines",
    )
