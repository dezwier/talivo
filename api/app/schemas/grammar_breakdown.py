"""Schemas for grammar breakdown API."""
from typing import Optional

from pydantic import BaseModel, Field

from app.core.config import settings


class GrammarBreakdownDailyQuotaResponse(BaseModel):
    """Daily grammar breakdown quota (breakdowns per day, user timezone)."""
    used_today: int = Field(..., description="Breakdowns requested today")
    limit: int = Field(
        ...,
        description=f"Daily limit ({settings.grammar_breakdown_limit_free} free, {settings.grammar_breakdown_limit_subscriber} subscriber)",
    )
    remaining_today: int = Field(..., description="Remaining breakdowns allowed today")
    is_subscriber: bool = Field(..., description="Whether the user is a subscriber (for client UX)")


class GrammarBreakdownItem(BaseModel):
    """One bullet: word group (in lemma language) + one-sentence explanation (in user's language)."""
    word_group: str = Field(..., description="The word or phrase chunk in the lemma's language")
    explanation: str = Field(..., description="One short grammatical explanation sentence in the user's language")


class GrammarBreakdownResponse(BaseModel):
    """Response for GET /grammar-breakdown/{lemma_id}."""
    breakdown: list[GrammarBreakdownItem] = Field(
        ...,
        description="List of word groups with grammatical explanations",
    )
    phrase_language_code: Optional[str] = Field(
        None,
        description="Language code of the phrase (lemma language).",
    )
    native_translation: Optional[str] = Field(
        None,
        description="Translation of the full phrase in the explanation (native) language, when different from phrase language.",
    )
