"""
A language pair whose last course catalog run failed: the nightly job tries other pairs first.
"""
from datetime import datetime

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class CourseCatalogFailure(SQLModel, table=True):
    """One row per pair whose latest catalog attempt failed; removed when the pair succeeds."""

    __tablename__ = "course_catalog_failure"
    __table_args__ = (
        UniqueConstraint(
            "native_language_code", "learning_language_code", name="uq_course_catalog_failure_pair"
        ),
    )

    id: int | None = Field(default=None, primary_key=True)
    native_language_code: str = Field(foreign_key="languages.code", max_length=2)
    learning_language_code: str = Field(foreign_key="languages.code", max_length=2)
    failed_at: datetime = Field(default_factory=datetime.utcnow)
