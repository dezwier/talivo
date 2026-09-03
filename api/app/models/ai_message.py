"""One turn in an AI conversation. Text is canonical; audio is optional delivery."""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class AiMessage(SQLModel, table=True):
    """User or assistant turn. `modality` is how this turn was produced or delivered."""

    __tablename__ = "ai_message"
    __table_args__ = (
        UniqueConstraint(
            "conversation_id",
            "seq",
            name="uq_ai_message_conversation_seq",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    conversation_id: int = Field(foreign_key="ai_conversation.id", index=True)
    role: str = Field(max_length=16)  # user | assistant
    text: str
    modality: str = Field(max_length=16)  # voice | text
    seq: int
    audio_mtime: Optional[int] = Field(default=None)
    # Words in `text`, counted at persist time. Feeds the communication track.
    word_count: int = Field(default=0)
    # Words credited once a turn has been assessed; null means "not assessed".
    correct_word_count: Optional[int] = Field(default=None)
    created_at: datetime = Field(default_factory=datetime.utcnow)
