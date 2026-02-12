"""
UserNotification model - in-app notifications (e.g. topic followed, topic shared).
No Relationship to User to avoid ambiguous FK (we have both user_id and actor_user_id).
"""
from sqlmodel import SQLModel, Field
from typing import Optional
from datetime import datetime
from sqlalchemy import Column, String as SAString


class UserNotificationType:
    """Notification type constants."""
    TOPIC_FOLLOWED = "topic_followed"
    TOPIC_SHARED = "topic_shared"


class UserNotification(SQLModel, table=True):
    """Stored notification for a user (e.g. someone followed their topic, or shared a topic with them)."""
    __tablename__ = "user_notification"

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id")  # Recipient
    type: str = Field(sa_column=Column(SAString, nullable=False))  # topic_followed | topic_shared
    topic_id: int = Field(foreign_key="topic.id")
    actor_user_id: int = Field(foreign_key="user.id")  # Who performed the action
    read: bool = Field(default=False)
    created_at: datetime = Field(default_factory=datetime.utcnow)
