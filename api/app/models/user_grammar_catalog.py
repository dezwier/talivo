"""
Per-user pin to a grammar catalog generation (model) for one language pair.
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class UserGrammarCatalog(SQLModel, table=True):
    """One pin per (user, native, learning): which catalog model they are on."""

    __tablename__ = "user_grammar_catalog"
    __table_args__ = (
        UniqueConstraint(
            "user_id",
            "native_language_code",
            "learning_language_code",
            name="uq_user_grammar_catalog_user_pair",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    native_language_code: str = Field(foreign_key="languages.code", max_length=2)
    learning_language_code: str = Field(foreign_key="languages.code", max_length=2)
    model: str = Field(max_length=128)
    time_inserted: datetime = Field(default_factory=datetime.utcnow)
