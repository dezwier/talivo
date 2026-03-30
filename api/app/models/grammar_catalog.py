"""
Grammar catalog model — YAML-imported grammar points per learning language.
"""
from typing import Optional

from sqlmodel import SQLModel, Field


class GrammarCatalog(SQLModel, table=True):
    """One grammar catalog entry (e.g. from assets/yaml/grammar_catalog/{code}.yaml)."""
    __tablename__ = "grammar_catalog"

    id: Optional[int] = Field(default=None, primary_key=True)
    language_code: str = Field(foreign_key="languages.code", max_length=2)
    name: str
    # Order of this feature within the YAML file for a given language (1..#features).
    # Backfilled from the YAML during import.
    step: Optional[int] = None
    description: str
    example: str
    cefr: str = Field(max_length=4)
