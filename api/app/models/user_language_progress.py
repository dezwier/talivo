"""Latched overall CEFR for one user and learning language."""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class UserLanguageProgress(SQLModel, table=True):
    """Highest overall CEFR awarded; never decreases when catalog content grows."""

    __tablename__ = "user_language_progress"
    __table_args__ = (
        UniqueConstraint(
            "user_id",
            "language_code",
            name="uq_user_language_progress_user_lang",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    cefr_level: Optional[str] = Field(default=None, max_length=4)
    updated_at: datetime = Field(default_factory=datetime.utcnow)
