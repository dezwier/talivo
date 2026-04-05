"""
Link grammar catalog entries to lemmas with a confidence score.
"""
from datetime import datetime

from sqlmodel import SQLModel, Field


class GrammarCatalogLemma(SQLModel, table=True):
    """Associates a grammar catalog row with a lemma (e.g. model-assigned mapping)."""
    __tablename__ = "grammar_tag"

    grammar_catalog_id: int = Field(foreign_key="grammar_catalog.id", primary_key=True)
    lemma_id: int = Field(foreign_key="lemma.id", primary_key=True)
    confidence_score: float
    is_primary: bool = Field(default=False)
    created_at: datetime = Field(default_factory=datetime.utcnow)
