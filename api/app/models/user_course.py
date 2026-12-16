"""
The catalog generation a user follows for a language pair (new generations do not move them).
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class UserCourse(SQLModel, table=True):
    """A user's pin on one generation of a pair's course."""

    __tablename__ = "user_course"
    __table_args__ = (
        UniqueConstraint(
            "user_id", "native_language_code", "learning_language_code", name="uq_user_course_pair"
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id")
    native_language_code: str = Field(foreign_key="languages.code", max_length=2)
    learning_language_code: str = Field(foreign_key="languages.code", max_length=2)
    generation: int
    time_inserted: datetime = Field(default_factory=datetime.utcnow)
