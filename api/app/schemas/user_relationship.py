"""Schemas for user-user relationships."""
from datetime import datetime
from typing import Optional

from pydantic import BaseModel


class UserRelationshipActionRequest(BaseModel):
    target_user_id: int


class UserRelationshipResponse(BaseModel):
    target_user_id: int
    relationship_type: str
    action_user_id: Optional[int] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None
