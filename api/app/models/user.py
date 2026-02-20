"""
User model.
"""
from sqlmodel import SQLModel, Field, Relationship
from typing import Optional, List
from datetime import datetime
import hashlib


class User(SQLModel, table=True):
    """User table - stores user information."""
    __tablename__ = "user"
    
    id: Optional[int] = Field(default=None, primary_key=True)
    username: str = Field(unique=True, index=True)  # Unique username
    email: str = Field(unique=True, index=True)  # Email address
    password: Optional[str] = Field(default=None)  # Hashed password; null for OAuth-only users
    lang_native: str  # Native language code
    lang_learning: str  # Learning language code
    created_at: datetime = Field(default_factory=datetime.utcnow)
    
    # Profile fields
    full_name: Optional[str] = Field(default=None)  # User's full name
    image_url: Optional[str] = Field(default=None)  # Profile image URL
    
    # Leitner algorithm configuration (Fibonacci only, no bin cap)
    leitner_interval_start: int = Field(default=5)  # Starting interval in hours
    
    # Daily goal
    daily_goal: int = Field(default=10)  # Daily training goal in minutes
    
    # Subscription (premium features, e.g. export)
    is_subscriber: bool = Field(default=False)
    
    # Admin: can publish topics publicly and share topics with other users
    is_admin: bool = Field(default=False)
    
    # IANA timezone for daily limits (e.g. "Europe/Brussels"). None = UTC.
    timezone: Optional[str] = Field(default=None)
    
    # Relationships
    user_lemmas: List["UserLemma"] = Relationship(back_populates="user")
    lessons: List["Lesson"] = Relationship(back_populates="user")
    user_topics: List["UserTopic"] = Relationship(back_populates="user")
    auth_identities: List["UserAuthIdentity"] = Relationship(back_populates="user")
    
    @staticmethod
    def hash_password(password: str) -> str:
        """Simple password hashing using SHA256."""
        return hashlib.sha256(password.encode()).hexdigest()
    
    def verify_password(self, password: str) -> bool:
        """Verify a password against the stored hash. Returns False if user has no password set."""
        if self.password is None:
            return False
        return self.password == self.hash_password(password)

