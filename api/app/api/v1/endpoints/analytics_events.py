"""POST /analytics/events: the phone's usage events (shared lfd-analytics)."""
from typing import Optional

from fastapi import Depends
from lfd_analytics import events_router

from app.core.analytics import analytics
from app.core.security import get_current_user_optional
from app.models.models import User


def _user_id(user: Optional[User] = Depends(get_current_user_optional)) -> Optional[int]:
    return user.id if user else None


router = events_router(analytics, user_id=_user_id)
