"""
Grammar catalog model — YAML-imported grammar points per native–learning pair.
"""
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import SQLModel, Field


class GrammarCatalog(SQLModel, table=True):
    """One grammar catalog entry for a native–learning pair (e.g. en-it.yaml)."""
    __tablename__ = "grammar_catalog"
    __table_args__ = (
        UniqueConstraint(
            "native_language_code",
            "learning_language_code",
            "name",
            name="uq_grammar_catalog_pair_name",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    native_language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    learning_language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    name: str
    # Order of this feature within the YAML file for a given pair (1..#features).
    # Backfilled from the YAML during import.
    step: Optional[int] = None
    description: str  # Native-language blurb about this feature of the learning language.
    example: str
    cefr: str = Field(max_length=4)
