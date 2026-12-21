"""
Lemma content versions: one stored AI generation per lemma and AI text model.
"""
from datetime import datetime

from sqlmodel import Field, SQLModel


class LemmaVersion(SQLModel, table=True):
    """One model's generated content of a lemma (lemma_service/versions.py decides who sees it).

    ``content`` is JSON text with exactly the AI-generated fields:
    ``{"ipa", "description", "entry_kind", "scripts": {script_id: text},
    "word": {"pos", "gender", "article", "example_sentence"} | null}``.
    The lemma's own rows (lemma, lemma_script, lemma_word) stay the canonical content.
    """
    __tablename__ = "lemma_version"

    lemma_id: int = Field(foreign_key="lemma.id", primary_key=True, ondelete="CASCADE")
    prompt_version: str | None = Field(default=None)
    model: str = Field(primary_key=True, max_length=64)
    content: str
    created_at: datetime = Field(default_factory=datetime.utcnow)
