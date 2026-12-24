"""
Exercise model.
"""
from datetime import datetime
from typing import TYPE_CHECKING, Optional

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.lesson import Lesson
    from app.models.user_lemma_script import UserLemmaScript


class Exercise(SQLModel, table=True):
    """Exercise table - tracks exercise sessions."""
    __tablename__ = "exercise"

    id: Optional[int] = Field(default=None, primary_key=True)
    user_lemma_script_id: Optional[int] = Field(default=None, foreign_key="user_lemma_script.id")
    lesson_id: int = Field(foreign_key="lesson.id")
    user_theory_card_id: Optional[int] = Field(default=None, foreign_key="user_theory_card.id", index=True)
    theory_question_id: Optional[int] = Field(default=None, foreign_key="theory_question.id", index=True)
    user_symbol_card_id: Optional[int] = Field(default=None, foreign_key="user_symbol_card.id", index=True)
    exercise_type: str  # Exercise type (e.g., "Match Info to Image", "Discovery", etc.)
    result: str  # Exercise result: 'success', 'hint', or 'fail'
    start_time: datetime
    end_time: datetime

    # Relationships
    user_lemma_script: Optional["UserLemmaScript"] = Relationship(back_populates="exercises")
    lesson: "Lesson" = Relationship(back_populates="exercises")

