"""
Notification schemas.
"""
from pydantic import BaseModel
from typing import Optional
from datetime import datetime


class UserNotificationResponse(BaseModel):
    """Single user notification (topic_followed, topic_shared)."""
    id: int
    type: str  # topic_followed | topic_shared
    topic_id: int
    topic_name: str
    actor_user_id: int
    actor_username: str
    read: bool
    created_at: datetime

    class Config:
        from_attributes = True


class UserNotificationsResponse(BaseModel):
    """List of user notifications."""
    notifications: list[UserNotificationResponse]
