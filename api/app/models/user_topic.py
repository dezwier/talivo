"""
UserTopic model - junction table for topic subscriptions.
"""
from datetime import datetime
from typing import TYPE_CHECKING, Optional

from sqlalchemy import Column
from sqlalchemy import String as SAString
from sqlmodel import Field, Relationship, SQLModel

from app.models.enums import TopicShareStatus

if TYPE_CHECKING:
    from app.models.topic import Topic
    from app.models.user import User


class UserTopic(SQLModel, table=True):
    """UserTopic junction table - allows users to subscribe to topics."""
    __tablename__ = "user_topic"

    user_id: int = Field(foreign_key="user.id", primary_key=True)
    topic_id: int = Field(foreign_key="topic.id", primary_key=True)
    owner: bool = Field(default=False)
    liked: bool = Field(default=False)
    subscribed: bool = Field(default=False)
    shared: bool = Field(default=False)
    share_status: str = Field(
        default=TopicShareStatus.NONE.value,
        sa_column=Column(SAString, nullable=False, server_default=TopicShareStatus.NONE.value),
    )
    share_requested_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    share_requested_at: Optional[datetime] = Field(default=None)
    share_responded_at: Optional[datetime] = Field(default=None)

    # Relationships
    user: "User" = Relationship(
        back_populates="user_topics",
        sa_relationship_kwargs={"foreign_keys": "[UserTopic.user_id]"},
    )
    topic: "Topic" = Relationship(back_populates="user_topics")

