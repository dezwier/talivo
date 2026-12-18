"""
User listing + per-user stats aggregation used by admin/community surfaces.
"""
from __future__ import annotations

from typing import List

from sqlmodel import Session, func, select

from app.models.models import User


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


