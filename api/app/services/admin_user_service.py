"""Admin user list and validation (delete reuses user_service.delete_user_account)."""
from __future__ import annotations

from typing import List, Optional, Sequence, Tuple

from sqlalchemy import asc, desc, func, or_
from sqlmodel import Session, select

from app.models.user import User
from app.utils.date_range import parse_range

ALLOWED_SORT_COLUMNS = frozenset(
    {
        "id",
        "username",
        "email",
        "created_at",
        "lang_native",
        "lang_learning",
        "is_admin",
        "trophy_write_count",
        "trophy_learn_count",
        "trophy_graduate_count",
    }
)


def validate_user_list_filters(*, sort_by: str, sort_dir: str) -> None:
    if sort_by not in ALLOWED_SORT_COLUMNS:
        raise ValueError(
            f"invalid sort_by: {sort_by}; allowed: {sorted(ALLOWED_SORT_COLUMNS)}"
        )
    if sort_dir not in ("asc", "desc"):
        raise ValueError("sort_dir must be asc or desc")


def _user_where(
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    native_languages: Optional[Sequence[str]],
    learning_languages: Optional[Sequence[str]],
    search: Optional[str],
) -> list:
    start, end = parse_range(from_s, to_s)
    clauses = [User.created_at >= start, User.created_at < end]
    if native_languages:
        clauses.append(User.lang_native.in_(list(native_languages)))
    if learning_languages:
        clauses.append(User.lang_learning.in_(list(learning_languages)))
    term = (search or "").strip()
    if term:
        pattern = f"%{term}%"
        clauses.append(
            or_(
                User.username.ilike(pattern),
                User.email.ilike(pattern),
                User.full_name.ilike(pattern),
            )
        )
    return clauses


def _sort_column(sort_by: str):
    return getattr(User, sort_by)


def list_users_admin(
    session: Session,
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    native_languages: Optional[List[str]],
    learning_languages: Optional[List[str]],
    search: Optional[str],
    sort_by: str,
    sort_dir: str,
    skip: int,
    limit: int,
) -> Tuple[List[User], int]:
    """Paginated user rows for the admin User tab table."""
    where = _user_where(
        from_s=from_s,
        to_s=to_s,
        native_languages=native_languages,
        learning_languages=learning_languages,
        search=search,
    )
    count_stmt = select(func.count(User.id)).where(*where)  # type: ignore[arg-type]
    raw_total = session.scalar(count_stmt)
    total_int = int(raw_total or 0)

    col = _sort_column(sort_by)
    order = asc(col) if sort_dir == "asc" else desc(col)
    stmt = (
        select(User)
        .where(*where)
        .order_by(order, User.id)  # type: ignore[arg-type]
        .offset(skip)
        .limit(limit)
    )
    rows = list(session.exec(stmt).all())
    return rows, total_int
