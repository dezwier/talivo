"""
Flashcard schemas.
"""
from typing import Any, Dict, List, Optional

from pydantic import BaseModel, Field


class ExportQuotaResponse(BaseModel):
    """Weekly export quota. For subscribers, limit/remaining_this_week/resets_at are null (unlimited)."""
    exported_this_week: int = Field(..., description="Exports performed this week")
    limit: Optional[int] = Field(None, description="Max exports per week (null = unlimited)")
    remaining_this_week: Optional[int] = Field(None, description="Remaining exports this week (null = unlimited)")
    resets_at: Optional[str] = Field(None, description="ISO datetime when quota resets (null = unlimited)")


class FlashcardExportRequest(BaseModel):
    """Request schema for flashcard PDF export. A7 cards laid out like the app card: photo, flag + phrase, IPA, description, example sentence. One card per page has 3 mm bleed (80×111 mm)."""
    concept_ids: List[int] = Field(
        ..., max_length=1500, description="Concept IDs to export, in print order (at most 1500)"
    )
    languages_front: List[str] = Field(..., description="Language code(s) for front side (native); first is used")
    languages_back: List[str] = Field(..., description="Language code(s) for back side (learning); first is used")
    arrange_for_a4: bool = Field(False, description="If true, arrange 8 A7 cards per A4 sheet (landscape), backs aligned for double-sided printing")
    landscape: bool = Field(True, description="Default true (older app builds send nothing and get it too). If true, cards lie on their side (105×74 mm): the photo beside the text, as wide as the text allows; on A4, 2×4 on an upright sheet")
    include_title_card: bool = Field(False, description="If true, add a title card (photo mosaic, topic, both languages) first, with the app and a QR code to it on its back, then a guide card (how to practise in Leitner boxes, in the native language), and a last card about the app; requires at least 6 cards")
    learning_script_codes: Optional[List[str]] = Field(
        None,
        description="Optional script codes for the learning (front) language; restricts multi-script phrase lines",
    )
    topic_id: Optional[int] = Field(
        None,
        description="The topic the cards were exported from: its name heads the title card (when the cards have it)",
    )


class FlashcardExportOut(BaseModel):
    """One export in the user's history. status: queued | running | ready | failed | expired."""
    id: str
    status: str
    created_at: Optional[str] = None
    finished_at: Optional[str] = None
    expires_at: Optional[str] = Field(None, description="When the file is deleted (ready exports)")
    card_count: int = Field(..., description="Cards asked for")
    printed_count: Optional[int] = Field(None, description="Cards in the PDF (cards missing a language are left out)")
    page_count: Optional[int] = None
    file_size: Optional[int] = Field(None, description="Bytes")
    filename: str
    language_front: Optional[str] = None
    language_back: Optional[str] = None
    # The topic the export was made from, by name.
    topic: Optional[str] = None
    arrange_for_a4: bool = False
    landscape: bool = False
    include_title_card: bool = False
    progress: Optional[Dict[str, Any]] = Field(
        None, description="While queued or running: stage (preparing | printing | saving), cards_done, cards_total"
    )
    error: Optional[str] = None


class FlashcardExportListOut(BaseModel):
    items: List[FlashcardExportOut]
    max_cards: int = Field(..., description="Most cards one export may hold")
    retention_days: int = Field(..., description="Days a finished PDF is kept")


class FlashcardExportDownloadOut(BaseModel):
    url: Optional[str] = Field(
        None, description="Signed link to the PDF, valid expires_in seconds; null: GET /flashcard-exports/{id}/file"
    )
    filename: str
    file_size: Optional[int] = None
    expires_in: int
