"""
Grammar catalog model — YAML feature plus optional LLM article, per native–learning pair.
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel

# Label of the current catalog generation, stored in grammar_catalog.model and
# grammar_question.model. It names the model that generated the first catalogs;
# catalogs are keyed by it, so it stays put when the LLM changes (now OpenAI via
# lfd-llm). Changing it starts a new generation for every pair.
DEFAULT_GRAMMAR_GENERATION_MODEL = "gemini-2.5-pro"


class GrammarCatalog(SQLModel, table=True):
    """One grammar point for a native–learning pair (YAML row, optional article)."""
    __tablename__ = "grammar_catalog"
    __table_args__ = (
        UniqueConstraint(
            "native_language_code",
            "learning_language_code",
            "name",
            "model",
            name="uq_grammar_catalog_pair_name_model",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    native_language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    learning_language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    name: str
    # The catalog generation's label (keys the generation; stays put when the LLM changes).
    model: str = Field(default=DEFAULT_GRAMMAR_GENERATION_MODEL, max_length=128, index=True)
    # The text model that wrote this generation's lesson list. None: made before it was recorded.
    llm_model: Optional[str] = Field(default=None, max_length=128)
    time_inserted: datetime = Field(default_factory=datetime.utcnow)
    # Order of this feature within the YAML file for a given pair (1..#features).
    # Backfilled from the YAML during import.
    step: Optional[int] = None
    description: str  # Native-language YAML blurb about this feature of the learning language.
    example: str
    cefr: str = Field(max_length=4)
    # LLM article (native language). Empty until grammar_articles has run. Each text
    # model's article is kept in grammar_article; these columns (and quiz_weight) mirror
    # the newest version (grammar_catalog_service/article_versions.py).
    title: Optional[str] = None
    article_description: Optional[str] = None
    text: Optional[str] = None
    article_model: Optional[str] = Field(default=None, max_length=128)
    article_time_inserted: Optional[datetime] = None
    # LLM quiz density. None until grammar_article_quiz has run.
    quiz_weight: Optional[str] = Field(default=None, max_length=16)


def catalog_has_article(feature: GrammarCatalog) -> bool:
    """True when the LLM article body is present."""
    return bool(str(feature.text or "").strip())
