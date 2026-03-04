"""Schemas for grammar breakdown API."""
from pydantic import BaseModel, Field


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
