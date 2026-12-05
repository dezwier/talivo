"""
User reports on content and users (shared lfd-moderation; see learnfromdata/shared/moderation/SPEC.md).

target_type "card": target_id is a concept id; lemma_source_id / lemma_target_id name the sides.
target_type "user": target_id is the reported user's id.
"""
from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class ContentReport(SQLModel, table=True):
    __tablename__ = "content_report"

    id: Optional[int] = Field(default=None, primary_key=True)
    target_type: str = Field(default="card", max_length=16)
    target_id: int
    lemma_source_id: Optional[int] = Field(default=None, foreign_key="lemma.id", ondelete="SET NULL")
    lemma_target_id: Optional[int] = Field(default=None, foreign_key="lemma.id", ondelete="SET NULL")
    reported_by_user_id: int = Field(foreign_key="user.id")
    owned_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    reason_text: Optional[str] = None
    reason_code: str = Field(max_length=64)
    status: str = Field(default="new", max_length=32)
    priority: Optional[int] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)
    image_url: Optional[str] = None
