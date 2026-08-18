"""AI conversation thread (one per user + learning language + topic run)."""
from datetime import datetime
from typing import Optional

from sqlalchemy import Index
from sqlmodel import Field, SQLModel


class AiConversation(SQLModel, table=True):
    """Persisted chat thread. CEFR is stored so level can vary later; v1 is always B1."""

    __tablename__ = "ai_conversation"
    __table_args__ = (
        Index(
            "ix_ai_conversation_user_lang_updated",
            "user_id",
            "language_code",
            "updated_at",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    language_code: str = Field(foreign_key="languages.code", max_length=2)
    cefr_level: str = Field(default="B1", max_length=2)
    title: Optional[str] = Field(default=None, max_length=120)
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)
