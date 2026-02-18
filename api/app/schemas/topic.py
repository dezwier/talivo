"""
Topic schemas.
"""
from pydantic import BaseModel
from typing import List, Optional
from datetime import datetime
from app.models.enums import TopicVisibility
from app.schemas.auth import UserResponse


class TopicResponse(BaseModel):
    """Topic response schema."""
    id: int
    name: str
    description: Optional[str] = None
    icon: Optional[str] = None
    created_by_user_id: int
    created_by_username: Optional[str] = None  # Creator display name for avatar/UI
    created_by_image_url: Optional[str] = None  # Creator avatar URL
    created_by_user: Optional[UserResponse] = None  # Full creator for profile drawer (same as leaderboard entries)
    visibility: TopicVisibility = TopicVisibility.PRIVATE
    liked_count: int = 0
    subscribed_count: int = 0
    shared_count: int = 0
    user_liked: Optional[bool] = None
    user_subscribed: Optional[bool] = None
    user_shared: Optional[bool] = None
    created_at: Optional[datetime] = None

    class Config:
        from_attributes = True


class CreateTopicRequest(BaseModel):
    """Request schema for creating a topic."""
    name: str
    description: Optional[str] = None
    icon: Optional[str] = None
    user_id: int  # Keep as user_id for backward compatibility in API, maps to created_by_user_id
    visibility: Optional[TopicVisibility] = TopicVisibility.PRIVATE


class UpdateTopicRequest(BaseModel):
    """Request schema for updating a topic."""
    name: Optional[str] = None
    description: Optional[str] = None
    icon: Optional[str] = None
    visibility: Optional[TopicVisibility] = None


class ShareTopicRequest(BaseModel):
    """Request schema for sharing a topic with a user."""
    target_user_id: int


class TopicsResponse(BaseModel):
    """Response schema for topics list. When pagination is used, total is set."""
    topics: List[TopicResponse]
    total: Optional[int] = None  # Total count when limit/offset are used


class SharedWithUserResponse(BaseModel):
    """Minimal user info for shared-with list."""
    id: int
    username: str
    full_name: Optional[str] = None
    image_url: Optional[str] = None

    class Config:
        from_attributes = True


class SharedWithResponse(BaseModel):
    """Response schema for list of users a topic is shared with."""
    users: List[SharedWithUserResponse]

