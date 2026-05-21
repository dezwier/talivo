"""Concept / lemma analytics aggregations."""
from datetime import datetime
from typing import List, Tuple

from sqlalchemy import case, func, or_
from sqlmodel import Session, select

from app.models.language import Language
from app.models.models import Concept, Lemma
from app.utils.date_range import parse_range


def get_concepts_over_time(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    entry_kinds: List[str] | None = None,
    scope: str = "card",
) -> List[Tuple[str, int]]:
    """Daily counts of concepts created in [from, to] (inclusive calendar days).

    Returns list of (date_str YYYY-MM-DD, count).
    """
    start, end = parse_range(from_s, to_s)
    if scope not in ("card", "lemma"):
        raise ValueError("scope must be card or lemma")
    if scope == "lemma":
        day_bucket = func.date_trunc("day", Lemma.created_at).label("day")
    else:
        day_bucket = func.date_trunc("day", Concept.created_at).label("day")
    kinds = [str(k).strip().lower() for k in (entry_kinds or []) if str(k).strip()]
    if scope == "lemma":
        stmt = select(day_bucket, func.count(Lemma.id)).where(Lemma.created_at >= start, Lemma.created_at < end)
        if kinds:
            stmt = stmt.where(Lemma.entry_kind.in_(kinds))
    else:
        count_expr = func.count(func.distinct(Concept.id)) if kinds else func.count(Concept.id)
        stmt = select(day_bucket, count_expr).where(Concept.created_at >= start, Concept.created_at < end)
        if kinds:
            stmt = stmt.join(Lemma, Lemma.concept_id == Concept.id).where(Lemma.entry_kind.in_(kinds))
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


def _concept_word_type_bucket():
    """Map null/blank concept.word_type to sentence for card-level distribution."""
    return case(
        (or_(Concept.word_type.is_(None), Concept.word_type == ""), "sentence"),
        else_=Concept.word_type,
    )


def get_entry_kind_distribution(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    entry_kinds: List[str] | None = None,
    scope: str = "card",
) -> List[Tuple[str, int]]:
    """Distribution in [from, to] (inclusive days).

    scope=lemma: lemma counts by entry_kind (word/phrase/sentence).
    scope=card: concept counts by word_type; null/blank word_type counts as sentence.
    """
    start, end = parse_range(from_s, to_s)
    if scope not in ("card", "lemma"):
        raise ValueError("scope must be card or lemma")
    kinds = [str(k).strip().lower() for k in (entry_kinds or []) if str(k).strip()]

    if scope == "lemma":
        stmt = (
            select(Lemma.entry_kind, func.count(Lemma.id).label("cnt"))
            .select_from(Lemma)
            .where(Lemma.created_at >= start, Lemma.created_at < end)
        )
        if kinds:
            stmt = stmt.where(Lemma.entry_kind.in_(kinds))
        stmt = stmt.group_by(Lemma.entry_kind).order_by(Lemma.entry_kind)
    else:
        bucket = _concept_word_type_bucket().label("category")
        stmt = (
            select(bucket, func.count(func.distinct(Concept.id)).label("cnt"))
            .select_from(Concept)
            .where(Concept.created_at >= start, Concept.created_at < end)
        )
        if kinds:
            stmt = stmt.join(Lemma, Lemma.concept_id == Concept.id).where(
                Lemma.entry_kind.in_(kinds)
            )
        stmt = stmt.group_by(bucket).order_by(func.count(func.distinct(Concept.id)).desc(), bucket)

    rows = session.exec(stmt).all()
    out: List[Tuple[str, int]] = []
    for category, cnt in rows:
        if category is None:
            continue
        out.append((str(category), int(cnt or 0)))
    return out


def get_lemmas_by_language(session: Session, *, scope: str = "lemma") -> List[Tuple[str, str, int]]:
    """Count entries per language and return (code, name, count) ordered by count descending.

    scope=lemma: count lemma rows.
    scope=card: count distinct concepts per language.
    """
    if scope not in ("card", "lemma"):
        raise ValueError("scope must be card or lemma")
    cnt = (
        func.count(func.distinct(Lemma.concept_id)).label("cnt")
        if scope == "card"
        else func.count(Lemma.id).label("cnt")
    )
    stmt = (
        select(Lemma.language_code, Language.name, cnt)
        .join(Language, Lemma.language_code == Language.code)
        .group_by(Lemma.language_code, Language.name)
        .order_by(cnt.desc())
    )
    rows = session.exec(stmt).all()
    return [(str(code), str(name), int(c)) for code, name, c in rows]
