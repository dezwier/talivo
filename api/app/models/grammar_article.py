"""
Grammar article versions: one LLM article per grammar catalog row and AI text model.
"""
from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class GrammarArticle(SQLModel, table=True):
    """One text model's article for a catalog row (grammar_catalog_service/article_versions.py
    decides who sees it). The quiz made from this article is the grammar_question rows with
    ``llm_model == model``; ``quiz_weight`` is None until grammar_article_quiz has run for it.

    The newest stored version is mirrored onto the grammar_catalog row (title,
    article_description, text, article_model, article_time_inserted, quiz_weight).
    """
    __tablename__ = "grammar_article"

    grammar_catalog_id: int = Field(foreign_key="grammar_catalog.id", primary_key=True, ondelete="CASCADE")
    model: str = Field(primary_key=True, max_length=128)
    title: str
    article_description: str
    text: str
    quiz_weight: Optional[str] = Field(default=None, max_length=16)
    created_at: datetime = Field(default_factory=datetime.utcnow)
