"""
UserLemmaScript model.
"""
from datetime import datetime
from typing import Optional, TYPE_CHECKING

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.exercise import Exercise
    from app.models.lemma import Lemma
    from app.models.script import Script
    from app.models.user import User


class UserLemmaScript(SQLModel, table=True):
    """UserLemmaScript table - tracks user progress per lemma script."""
    __tablename__ = "user_lemma_script"

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id")
    lemma_id: int = Field(foreign_key="lemma.id")
    script_id: int = Field(foreign_key="script.id")
    created_time: datetime = Field(default_factory=datetime.utcnow)
    last_review_time: Optional[datetime] = None
    leitner_bin: int = Field(default=0)
    next_review_at: Optional[datetime] = None
    graduated_at: Optional[datetime] = Field(default=None)

    user: "User" = Relationship(back_populates="user_lemma_scripts")
    lemma: "Lemma" = Relationship(back_populates="user_lemma_scripts")
    script: "Script" = Relationship(back_populates="user_lemma_links")
    exercises: list["Exercise"] = Relationship(back_populates="user_lemma_script")
