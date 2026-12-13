"""
ConceptTopic model - junction table for many-to-many relationship between concepts and topics.
"""
from typing import TYPE_CHECKING, Optional

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.concept import Concept
    from app.models.topic import Topic


class ConceptTopic(SQLModel, table=True):
    """ConceptTopic junction table - allows concepts to belong to multiple topics."""
    __tablename__ = "concept_topic"

    concept_id: int = Field(foreign_key="concept.id", primary_key=True)
    topic_id: int = Field(foreign_key="topic.id", primary_key=True)
    # A vocab pack lists its cards in a fixed order, group by group ("family", "body parts").
    # Null in decks without an order (user decks).
    position: Optional[int] = None
    group_name: Optional[str] = None

    # Relationships
    concept: "Concept" = Relationship(back_populates="concept_topics")
    topic: "Topic" = Relationship(back_populates="concept_topics")

