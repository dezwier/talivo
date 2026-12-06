"""
Topic model.
"""
from datetime import datetime
from typing import TYPE_CHECKING, List, Optional

from sqlalchemy import Column
from sqlalchemy import String as SAString
from sqlmodel import Field, Relationship, SQLModel

from app.models.enums import TopicVisibility, TopicWordType

if TYPE_CHECKING:
    from app.models.concept_topic import ConceptTopic
    from app.models.user_topic import UserTopic


class Topic(SQLModel, table=True):
    """Topic table for grouping concepts. Ownership is in user_topic.owner."""
    __tablename__ = "topic"

    id: Optional[int] = Field(default=None, primary_key=True)
    name: str
    description: Optional[str] = None
    icon: Optional[str] = None  # Single emoji character
    visibility: TopicVisibility = Field(
        default=TopicVisibility.PRIVATE,
        sa_column=Column(SAString, default=TopicVisibility.PRIVATE.value)
    )  # 'public' or 'private' - stored as string, converted to enum
    word_type: TopicWordType = Field(
        default=TopicWordType.SENTENCES,
        sa_column=Column(SAString, default=TopicWordType.SENTENCES.value)
    )  # 'words' or 'sentences' - deck kind
    created_at: datetime = Field(default_factory=datetime.utcnow)

    # Relationships
    concept_topics: List["ConceptTopic"] = Relationship(back_populates="topic")
    user_topics: List["UserTopic"] = Relationship(back_populates="topic")

