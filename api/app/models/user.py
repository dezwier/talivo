"""
User model.
"""
from datetime import datetime
from typing import TYPE_CHECKING, List, Optional

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.lesson import Lesson
    from app.models.subscription import Subscription
    from app.models.trophy import Trophy
    from app.models.user_device_token import UserDeviceToken
    from app.models.user_lemma_script import UserLemmaScript
    from app.models.user_topic import UserTopic


class User(SQLModel, table=True):
    """User table - stores user information."""
    __tablename__ = "user"

    id: Optional[int] = Field(default=None, primary_key=True)
    username: str = Field(unique=True, index=True)  # Unique username
    email: str = Field(unique=True, index=True)  # Email address
    firebase_uid: Optional[str] = Field(default=None, unique=True, index=True)  # Firebase Auth UID; set after migration
    lang_native: str  # Native language code
    lang_learning: str  # Learning language code
    created_at: datetime = Field(default_factory=datetime.utcnow)

    # Profile fields
    full_name: Optional[str] = Field(default=None)  # User's full name
    avatar: Optional[str] = Field(default=None, max_length=8)  # Shared avatar id (lfd_account); None = fallback

    # Legacy per-user interval-start preference kept for backward compatibility.
    leitner_interval_start: int = Field(default=5)  # Starting interval in hours

    # Daily goal
    daily_goal: int = Field(default=10)  # Daily training goal in minutes

    # Admin: can publish topics publicly and share topics with other users
    is_admin: bool = Field(default=False)

    # IANA timezone for daily limits (e.g. "Europe/Brussels"). None = UTC.
    timezone: Optional[str] = Field(default=None)

    # Right answers in a row, across lessons and across symbols, words and rules: the run the
    # user is on and the longest ever (user_service.streaks; kept as each lesson is recorded).
    answer_streak: int = Field(default=0, sa_column_kwargs={"server_default": "0"})
    answer_streak_best: int = Field(default=0, sa_column_kwargs={"server_default": "0"})

    # Denormalized trophy counts (incremented when a trophy is awarded; never decremented).
    trophy_write_count: int = Field(default=0)
    trophy_learn_count: int = Field(default=0)
    trophy_graduate_count: int = Field(default=0)

    # Push notification preferences
    # Which model's version of AI content the user sees (None: the newest; ai_model_service).
    ai_text_model: Optional[str] = Field(default=None, max_length=64)
    ai_image_model: Optional[str] = Field(default=None, max_length=64)
    push_card_creation_enabled: bool = Field(default=True)
    push_cards_due_enabled: bool = Field(default=True)
    push_daily_reminder_enabled: bool = Field(default=True)
    push_trophy_enabled: bool = Field(default=True)
    push_sharing_enabled: bool = Field(default=True)
    push_friend_requests_enabled: bool = Field(default=True)
    # Daily reminder time as minutes since midnight (0-1439). Default 480 = 8:00.
    daily_reminder_minutes: int = Field(default=480)
    # Last time a daily reminder push was sent (UTC naive). Used to avoid duplicate sends in one local day.
    last_daily_reminder_sent_at: Optional[datetime] = Field(default=None)
    # When we last sent a "cards due" push/in-app (to avoid spamming; one per ~24h).
    last_due_notification_sent_at: Optional[datetime] = Field(default=None)
    # Last due-cards count we observed (for 9→10 transition detection in notification cron).
    last_known_due_cards_count: Optional[int] = Field(default=None)

    # Relationships
    user_lemma_scripts: List["UserLemmaScript"] = Relationship(back_populates="user")
    trophies: List["Trophy"] = Relationship(back_populates="user")
    lessons: List["Lesson"] = Relationship(back_populates="user")
    user_topics: List["UserTopic"] = Relationship(
        back_populates="user",
        sa_relationship_kwargs={"foreign_keys": "[UserTopic.user_id]"},
    )
    device_tokens: List["UserDeviceToken"] = Relationship(back_populates="user")
    subscriptions: List["Subscription"] = Relationship(back_populates="user")

