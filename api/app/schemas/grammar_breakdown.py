"""Schemas for grammar breakdown API."""
from typing import Optional

from pydantic import BaseModel, Field, model_validator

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
    """One bullet: either a lemma-language chunk (phrases/sentences) or a native-language feature label (words)."""

    word_group: Optional[str] = Field(
        None,
        description="Phrase or sentence chunk in the lemma's language (not used for word lemmas).",
    )
    feature: Optional[str] = Field(
        None,
        description="Short feature heading in the user's language (word lemmas only).",
    )
    explanation: str = Field(
        ...,
        description="One short explanation sentence in the user's language.",
    )

    @model_validator(mode="after")
    def exactly_one_label(self) -> "GrammarBreakdownItem":
        wg = (self.word_group or "").strip()
        ft = (self.feature or "").strip()
        if bool(wg) + bool(ft) != 1:
            raise ValueError("Exactly one of word_group or feature must be non-empty")
        return self


class GrammarBreakdownResponse(BaseModel):
    """Response for GET /grammar-breakdown/{lemma_id}."""
    breakdown: list[GrammarBreakdownItem] = Field(
        ...,
        description="Grammatical breakdown bullets (word_group or feature + explanation per item).",
    )
    phrase_language_code: Optional[str] = Field(
        None,
        description="Language code of the phrase (lemma language).",
    )
    native_translation: Optional[str] = Field(
        None,
        description="Translation of the full phrase in the explanation (native) language, when different from phrase language.",
    )
