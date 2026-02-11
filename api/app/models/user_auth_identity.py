"""
UserAuthIdentity model - links a user to an auth provider (password, google, apple).
"""
from sqlalchemy import UniqueConstraint
from sqlmodel import SQLModel, Field, Relationship
from typing import Optional, List
from datetime import datetime


class UserAuthIdentity(SQLModel, table=True):
    """Links a user to an auth provider. Unique per (provider, provider_user_id)."""
    __tablename__ = "user_auth_identity"
    __table_args__ = (UniqueConstraint("provider", "provider_user_id", name="uq_user_auth_identity_provider_provider_user_id"),)

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id")
    provider: str = Field(index=True)  # 'password' | 'google' | 'apple'
    provider_user_id: str = Field(index=True)
    email: Optional[str] = Field(default=None)
    created_at: datetime = Field(default_factory=datetime.utcnow)

    # Relationships
    user: Optional["User"] = Relationship(back_populates="auth_identities")
