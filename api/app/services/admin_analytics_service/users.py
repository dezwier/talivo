"""User analytics aggregations."""
from datetime import datetime
from typing import List, Tuple

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.language import Language
from app.models.user import User
from app.utils.date_range import parse_range


def get_users_over_time(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    native_languages: List[str] | None = None,
    learning_languages: List[str] | None = None,
) -> List[Tuple[str, int]]:
    """Daily counts of users created in [from, to] (inclusive calendar days).

    Optional filters: non-empty native_languages / learning_languages restrict rows.
    """
    start, end = parse_range(from_s, to_s)
    day_bucket = func.date_trunc("day", User.created_at).label("day")
    stmt = (
        select(day_bucket, func.count(User.id))
        .where(User.created_at >= start, User.created_at < end)
    )
    if native_languages:
        stmt = stmt.where(User.lang_native.in_(native_languages))
    if learning_languages:
        stmt = stmt.where(User.lang_learning.in_(learning_languages))
    stmt = stmt.group_by(day_bucket).order_by(day_bucket)
    rows = session.exec(stmt).all()
    out: List[Tuple[str, int]] = []
    for day_val, cnt in rows:
        if day_val is None:
            continue
        if isinstance(day_val, datetime):
            date_str = day_val.strftime("%Y-%m-%d")
        else:
            date_str = str(day_val)[:10]
        out.append((date_str, int(cnt)))
    return out


def get_user_filter_dimensions(session: Session) -> Tuple[List[Tuple[str, str]], List[Tuple[str, str]]]:
    """Distinct (language_code, display name) for native and learning languages on user rows."""
    stmt_native = (
        select(User.lang_native, Language.name)
        .join(Language, User.lang_native == Language.code)
        .distinct()
        .order_by(User.lang_native)
    )
    native_rows = session.exec(stmt_native).all()
    natives = [(str(code), str(name)) for code, name in native_rows]

    stmt_learn = (
        select(User.lang_learning, Language.name)
        .join(Language, User.lang_learning == Language.code)
        .distinct()
        .order_by(User.lang_learning)
    )
    learn_rows = session.exec(stmt_learn).all()
    learning = [(str(code), str(name)) for code, name in learn_rows]

    return natives, learning
