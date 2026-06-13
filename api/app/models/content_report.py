"""
Content report (user-reported UGC).
"""
from sqlmodel import SQLModel, Field
from typing import Optional
from datetime import datetime


class ContentReport(SQLModel, table=True):
    __tablename__ = "content_report"

    id: Optional[int] = Field(default=None, primary_key=True)
    concept_id: Optional[int] = Field(default=None, foreign_key="concept.id")
    lemma_source_id: Optional[int] = Field(default=None, foreign_key="lemma.id")
    lemma_target_id: Optional[int] = Field(default=None, foreign_key="lemma.id")
    report_target_type: str = Field(default="card", max_length=16)
    reported_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    reported_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    owned_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    reason_text: Optional[str] = None
    reason_code: str = Field(max_length=64)
    status: str = Field(default="new", max_length=32)
    priority: Optional[int] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)
    image_url: Optional[str] = None
