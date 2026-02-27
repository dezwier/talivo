"""
Notification schemas.
"""
from pydantic import BaseModel
from typing import Optional
from datetime import datetime


class UserNotificationResponse(BaseModel):
    """Single user notification (topic_followed, topic_shared, cards_due, card_ready, card_edit, batch_ready, trophy_awarded)."""
    id: int
    type: str  # topic_followed | topic_shared | cards_due | card_ready | card_edit | batch_ready | trophy_awarded
    topic_id: Optional[int] = None
    topic_name: str = ""
    actor_user_id: Optional[int] = None
    actor_username: str = ""
    concept_id: Optional[int] = None  # For card_ready, card_edit
    concept_term: str = ""  # For card_ready, card_edit display
    batch_count: Optional[int] = None  # For batch_ready
    trophy_id: Optional[int] = None  # For trophy_awarded: link to trophy row
    read: bool
    created_at: datetime

    class Config:
        from_attributes = True


class UserNotificationsResponse(BaseModel):
    """List of user notifications and live cards-due count for in-app display."""
    notifications: list[UserNotificationResponse]
    cards_due_count: int = 0
