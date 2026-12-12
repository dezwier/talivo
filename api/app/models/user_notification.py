"""
UserNotification model - in-app notifications (e.g. topic followed, topic shared).

In-app rows are created only when the matching Settings toggle is on (same prefs as
push). Daily reminder is push-only. The UI always displays created_at as the
notification time so notifications are consistent across web and mobile. When adding
new types, create the row at event time (if allowed) and rely on created_at for display.
No Relationship to User to avoid ambiguous FK (we have both user_id and actor_user_id).
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import Column, Index
from sqlalchemy import String as SAString
from sqlmodel import Field, SQLModel


class UserNotificationType:
    """Notification type constants."""
    TOPIC_FOLLOWED = "topic_followed"
    TOPIC_SHARED = "topic_shared"
    CARDS_DUE = "cards_due"
    CARD_READY = "card_ready"
    CARD_EDIT = "card_edit"
    BATCH_READY = "batch_ready"
    TROPHY_AWARDED = "trophy_awarded"
    TOPIC_SHARE_REQUEST_RECEIVED = "topic_share_request_received"
    TOPIC_SHARE_REQUEST_ACCEPTED = "topic_share_request_accepted"
    TOPIC_SHARE_REQUEST_DECLINED = "topic_share_request_declined"
    TOPIC_SHARE_REQUEST_CANCELLED = "topic_share_request_cancelled"
    TOPIC_SHARE_REQUEST_ROLE_CO_OWNER = "topic_share_request_role_co_owner"
    TOPIC_SHARE_REQUEST_ROLE_VIEWER = "topic_share_request_role_viewer"
    FRIEND_REQUEST_RECEIVED = "friend_request_received"
    FRIEND_REQUEST_ACCEPTED = "friend_request_accepted"
    FLASHCARD_EXPORT_READY = "flashcard_export_ready"
    FLASHCARD_EXPORT_FAILED = "flashcard_export_failed"


class UserNotification(SQLModel, table=True):
    """Stored notification for a user (topic followed/shared, cards_due, card_ready, card_edit, batch_ready, trophy_awarded)."""
    __tablename__ = "user_notification"
    # Unread lookups per user (badge count, cards-due checks) run on every push and cron tick.
    __table_args__ = (Index("ix_user_notification_user_id_read", "user_id", "read"),)

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id")  # Recipient
    type: str = Field(sa_column=Column(SAString, nullable=False))  # topic_followed | topic_shared | cards_due | card_ready | card_edit | batch_ready | trophy_awarded
    topic_id: Optional[int] = Field(default=None, foreign_key="topic.id")  # None for cards_due, card_ready, card_edit, batch_ready, trophy_awarded
    actor_user_id: Optional[int] = Field(default=None, foreign_key="user.id")  # None for cards_due, card_ready, card_edit, batch_ready, trophy_awarded
    concept_id: Optional[int] = Field(default=None, foreign_key="concept.id")  # For card_ready, card_edit; None for batch_ready, trophy_awarded
    batch_count: Optional[int] = Field(default=None)  # For batch_ready: number of cards in the batch
    trophy_id: Optional[int] = Field(default=None, foreign_key="trophy.id")  # For trophy_awarded: the awarded trophy
    # For flashcard_export_ready/failed (batch_count holds the card count). No foreign key:
    # the row stays when the export is swept; deleting an export deletes its rows.
    flashcard_export_id: Optional[str] = Field(default=None, max_length=36, index=True)
    read: bool = Field(default=False)
    created_at: datetime = Field(default_factory=datetime.utcnow)
