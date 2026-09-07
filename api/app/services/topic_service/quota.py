"""Topic islands quota for free users. Subscribers have unlimited."""
from typing import Optional

from sqlmodel import Session, select
from sqlalchemy import func

from app.services.platform_config import PlatformConfigKey, get_int
from app.models.user_topic import UserTopic


def get_owned_topic_count(session: Session, user_id: int) -> int:
    """Count topics the user owns (UserTopic with user_id and owner=True)."""
    result = session.exec(
        select(func.count()).select_from(UserTopic).where(
            UserTopic.user_id == user_id,
            UserTopic.owner == True,  # noqa: E712
        )
    ).one()
    return result or 0


def get_topic_islands_limit(
    is_subscriber: bool, *, is_admin: bool = False
) -> Optional[int]:
    """Return max topic islands for the user. None means unlimited (subscribers, admins)."""
    if is_admin or is_subscriber:
        return None
    return get_int(PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE)
