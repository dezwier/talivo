"""
Lesson model.
"""
from datetime import datetime
from typing import TYPE_CHECKING, List, Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.exercise import Exercise
    from app.models.language import Language
    from app.models.user import User


class Lesson(SQLModel, table=True):
    """Lesson table - tracks lesson sessions."""
    __tablename__ = "lesson"
    __table_args__ = (
        UniqueConstraint("user_id", "client_id", name="uq_lesson_user_client_id"),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id")
    learning_language: str = Field(foreign_key="languages.code", max_length=2)  # Learning language code
    kind: str  # Lesson kind: 'new', 'learned', or 'all'
    start_time: datetime
    end_time: datetime
    # The app's id of this lesson (a retried save is recorded once); null for older builds.
    client_id: Optional[str] = Field(default=None, max_length=64)

    # Relationships
    user: "User" = Relationship(back_populates="lessons")
    language: "Language" = Relationship()
    exercises: List["Exercise"] = Relationship(back_populates="lesson")

