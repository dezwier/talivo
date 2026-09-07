"""Admin user list and update schemas."""

from datetime import datetime
from typing import List, Optional

from pydantic import BaseModel, EmailStr, Field


class UserAdminListItem(BaseModel):
    """Single user row for the admin User tab table."""

    id: int
    username: str
    email: str
    full_name: Optional[str] = None
    lang_native: str
    lang_learning: str
    created_at: datetime
    is_admin: bool = False
    is_subscriber: bool = False
    timezone: Optional[str] = None
    trophy_write_count: int = 0
    trophy_learn_count: int = 0
    trophy_graduate_count: int = 0
    daily_goal: int = 10

class UserAdminListResponse(BaseModel):
    items: List[UserAdminListItem]
    total: int = Field(..., ge=0)

class UserAdminUpdateRequest(BaseModel):
    """Partial update for a user row in the admin User tab."""

    username: Optional[str] = Field(None, min_length=3, max_length=50)
    email: Optional[EmailStr] = None
    full_name: Optional[str] = Field(None, max_length=200)
    lang_native: Optional[str] = Field(None, max_length=8)
    lang_learning: Optional[str] = Field(None, max_length=8)
    is_admin: Optional[bool] = None
    is_subscriber: Optional[bool] = None
