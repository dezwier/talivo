"""
Exercise model.
"""
from sqlmodel import SQLModel, Field, Relationship
from typing import Optional
from datetime import datetime


class Exercise(SQLModel, table=True):
    """Exercise table - tracks exercise sessions."""
    __tablename__ = "exercise"
    
    id: Optional[int] = Field(default=None, primary_key=True)
    user_lemma_id: Optional[int] = Field(default=None, foreign_key="user_lemma.id")
    user_lemma_script_id: Optional[int] = Field(default=None, foreign_key="user_lemma_script.id")
    lesson_id: int = Field(foreign_key="lesson.id")
    exercise_type: str  # Exercise type (e.g., "Match Info to Image", "Discovery", etc.)
    result: str  # Exercise result: 'success', 'hint', or 'fail'
    start_time: datetime
    end_time: datetime
    
    # Relationships
    user_lemma: Optional["UserLemma"] = Relationship(back_populates="exercises")
    user_lemma_script: Optional["UserLemmaScript"] = Relationship(back_populates="exercises")
    lesson: "Lesson" = Relationship(back_populates="exercises")

