"""Admin analytics aggregations (concepts over time, lemmas by language)."""
from datetime import date, datetime, timedelta
from typing import List, Tuple

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.exercise import Exercise
from app.models.language import Language
from app.models.models import Concept, Lemma


def _parse_range(
    from_s: str | None,
    to_s: str | None,
) -> Tuple[datetime, datetime]:
    """Return [start, end) naive UTC datetimes for filtering created_at."""
    try:
        if to_s:
            to_d = date.fromisoformat(to_s.strip()[:10])
        else:
            to_d = date.today()
        if from_s:
            from_d = date.fromisoformat(from_s.strip()[:10])
        else:
            from_d = to_d - timedelta(days=89)
    except ValueError as exc:
        raise ValueError("from and to must be YYYY-MM-DD") from exc
    if from_d > to_d:
        raise ValueError("from must be on or before to")
    start = datetime(from_d.year, from_d.month, from_d.day)
    end = datetime(to_d.year, to_d.month, to_d.day) + timedelta(days=1)
    return start, end


def get_concepts_over_time(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
) -> List[Tuple[str, int]]:
    """
    Daily counts of concepts created in [from, to] (inclusive calendar days).

    Returns list of (date_str YYYY-MM-DD, count).
    """
    start, end = _parse_range(from_s, to_s)
    day_bucket = func.date_trunc("day", Concept.created_at).label("day")
    stmt = (
        select(day_bucket, func.count(Concept.id))
        .where(Concept.created_at >= start, Concept.created_at < end)
        .group_by(day_bucket)
        .order_by(day_bucket)
    )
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


def get_exercises_over_time(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
) -> List[Tuple[str, int]]:
    """
    Daily counts of exercises completed (by end_time) in [from, to] (inclusive calendar days).

    Returns list of (date_str YYYY-MM-DD, count).
    """
    start, end = _parse_range(from_s, to_s)
    day_bucket = func.date_trunc("day", Exercise.end_time).label("day")
    stmt = (
        select(day_bucket, func.count(Exercise.id))
        .where(Exercise.end_time >= start, Exercise.end_time < end)
        .group_by(day_bucket)
        .order_by(day_bucket)
    )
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


def get_lemmas_by_language(session: Session) -> List[Tuple[str, str, int]]:
    """Count lemmas per language; returns (code, name, count) ordered by count descending."""
    cnt = func.count(Lemma.id).label("cnt")
    stmt = (
        select(Lemma.language_code, Language.name, cnt)
        .join(Language, Lemma.language_code == Language.code)
        .group_by(Lemma.language_code, Language.name)
        .order_by(cnt.desc())
    )
    rows = session.exec(stmt).all()
    return [(str(code), str(name), int(c)) for code, name, c in rows]
