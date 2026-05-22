"""Platform configuration overrides stored in the database."""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class AppSetting(SQLModel, table=True):
    __tablename__ = "app_setting"  # type: ignore[assignment]

    key: str = Field(primary_key=True, max_length=64)
    value_json: str = Field(description="JSON-serialized value")
    updated_at: datetime
    updated_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
