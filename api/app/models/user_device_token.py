"""
UserDeviceToken model - FCM (or other push) device tokens per user.
"""
from datetime import datetime
from typing import TYPE_CHECKING, Optional

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.user import User


class UserDeviceToken(SQLModel, table=True):
    """Stores push device tokens for a user (e.g. FCM)."""
    __tablename__ = "user_device_token"

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id")
    token: str = Field(index=True, unique=True)  # FCM token; unique across users
    platform: str = Field(default="android")  # android | ios | web
    created_at: datetime = Field(default_factory=datetime.utcnow)
    last_used_at: Optional[datetime] = Field(default=None)

    user: Optional["User"] = Relationship(back_populates="device_tokens")
