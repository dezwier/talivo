"""
User listing + per-user stats aggregation used by admin/community surfaces.
"""
from __future__ import annotations

from collections import defaultdict
from typing import List, Optional, Tuple

from sqlalchemy.orm import aliased
from sqlmodel import Session, func, select

from app.models.models import Lemma, User
from app.models.user_lemma_script import UserLemmaScript
from app.schemas.leaderboard import UserLanguageStat, UserWithStatsResponse
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.subscription_service import get_subscriber_user_ids
from app.utils.text_utils import iter_word_tokens


def count_users(session: Session) -> int:
    """Total user rows."""
    return int(session.exec(select(func.count()).select_from(User)).one() or 0)


def list_users_sorted_by_username(
    session: Session,
    *,
    offset: int,
    limit: int,
) -> List[User]:
    """Paginated users ordered by ``username``."""
    return list(
        session.exec(
            select(User)
            .order_by(User.username)  # type: ignore[attr-defined]
            .offset(offset)
            .limit(limit)
        ).all()
    )


def get_users_by_ids(session: Session, user_ids: List[int]) -> List[User]:
    """Users matching any of ``user_ids``. Empty list shortcut."""
    if not user_ids:
        return []
    return session.exec(select(User).where(User.id.in_(user_ids))).all()  # type: ignore[attr-defined]


