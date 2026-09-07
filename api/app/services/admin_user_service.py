"""Admin user list, update, and validation (delete reuses user_service.delete_user_account)."""
from __future__ import annotations

from typing import List, Optional, Sequence, Tuple

from sqlalchemy import asc, desc, func, or_
from sqlmodel import Session, select

from app.models.language import Language
from app.models.user import User
from app.services.language_availability_service import assert_language_enabled
from app.services.subscription_service.service import (
    grant_legacy_subscription,
    revoke_user_subscriber_access,
)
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


def _validate_language_code(session: Session, code: str, *, field: str) -> str:
    normalized = code.strip()
    if not normalized:
        raise ValueError(f"{field} is required")
    normalized = assert_language_enabled(session, normalized, field=field)
    language = session.exec(select(Language).where(Language.code == normalized)).first()
    if not language:
        raise ValueError(f"Invalid language code: {normalized}")
    return normalized


def update_user_admin(
    session: Session,
    *,
    user_id: int,
    acting_admin_id: int,
    username: Optional[str] = None,
    email: Optional[str] = None,
    full_name: Optional[str] = None,
    lang_native: Optional[str] = None,
    lang_learning: Optional[str] = None,
    is_admin: Optional[bool] = None,
    is_subscriber: Optional[bool] = None,
) -> User:
    """Apply admin edits to a user profile. Caller must commit."""
    user = session.get(User, user_id)
    if user is None:
        raise ValueError("User not found")

    if username is not None:
        trimmed = username.strip()
        if len(trimmed) < 3:
            raise ValueError("Username must be at least 3 characters")
        if trimmed != user.username:
            existing = session.exec(select(User).where(User.username == trimmed)).first()
            if existing and existing.id != user.id:
                raise ValueError("Username already exists")
            user.username = trimmed

    if email is not None:
        normalized_email = email.strip().lower()
        if normalized_email != user.email.lower():
            existing = session.exec(
                select(User).where(func.lower(User.email) == normalized_email)
            ).first()
            if existing and existing.id != user.id:
                raise ValueError("Email already exists")
            user.email = normalized_email

    if full_name is not None:
        user.full_name = full_name.strip() or None

    if lang_native is not None:
        user.lang_native = _validate_language_code(session, lang_native, field="lang_native")

    if lang_learning is not None:
        if lang_learning.strip():
            user.lang_learning = _validate_language_code(
                session, lang_learning, field="lang_learning"
            )
        else:
            user.lang_learning = ""

    if is_admin is not None:
        if user_id == acting_admin_id and not is_admin:
            raise ValueError("Cannot remove admin from your own account")
        user.is_admin = is_admin

    if is_subscriber is not None:
        if is_subscriber:
            grant_legacy_subscription(session, user_id)
        else:
            revoke_user_subscriber_access(session, user_id)

    session.add(user)
    session.flush()
    session.refresh(user)
    return user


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
