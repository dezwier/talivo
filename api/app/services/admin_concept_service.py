"""Admin concept list (filters, sort, pagination)."""
from __future__ import annotations

from typing import List, Optional, Sequence, Tuple

from sqlalchemy import asc, desc, exists, func, or_, select
from sqlmodel import Session

from app.models.models import Concept, Lemma
from app.utils.date_range import parse_range

ALLOWED_ENTRY_KINDS = frozenset({"word", "phrase", "sentence"})
ALLOWED_SORT_COLUMNS = frozenset(
    {
        "id",
        "user_id",
        "updated_by_user_id",
        "term",
        "description",
        "cefr",
        "example_sentence",
        "word_type",
        "attribution",
        "photo_created_at",
        "created_at",
        "updated_at",
        "lemma_count",
    }
)


def validate_concept_list_filters(
    *,
    entry_kinds: Optional[Sequence[str]],
    sort_by: str,
    sort_dir: str,
) -> None:
    if entry_kinds:
        for kind in entry_kinds:
            if kind not in ALLOWED_ENTRY_KINDS:
                raise ValueError(
                    f"invalid entry_kind: {kind}; allowed: {sorted(ALLOWED_ENTRY_KINDS)}"
                )
    if sort_by not in ALLOWED_SORT_COLUMNS:
        raise ValueError(
            f"invalid sort_by: {sort_by}; allowed: {sorted(ALLOWED_SORT_COLUMNS)}"
        )
    if sort_dir not in ("asc", "desc"):
        raise ValueError("sort_dir must be asc or desc")


def get_concept_filter_dimensions(session: Session) -> Tuple[List[str], List[str]]:
    """Distinct cefr and word_type values on concepts (for admin filter UI)."""
    cefr_levels = sorted(
        {
            str(v)
            for v in session.scalars(
                select(Concept.cefr)
                .where(Concept.cefr.isnot(None), Concept.cefr != "")
                .distinct()
                .order_by(Concept.cefr)
            ).all()
            if v is not None
        }
    )
    word_types = sorted(
        {
            str(v)
            for v in session.scalars(
                select(Concept.word_type)
                .where(Concept.word_type.isnot(None), Concept.word_type != "")
                .distinct()
                .order_by(Concept.word_type)
            ).all()
            if v is not None
        }
    )
    return cefr_levels, word_types


def list_concepts_admin(
    session: Session,
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    entry_kinds: Optional[List[str]],
    cefr_levels: Optional[List[str]],
    word_types: Optional[List[str]],
    language_codes: Optional[List[str]],
    user_id: Optional[int],
    term_contains: Optional[str],
    sort_by: str,
    sort_dir: str,
    skip: int,
    limit: int,
) -> Tuple[List[Tuple[Concept, int]], int]:
    """Paginated concept rows with lemma_count; filters on created_at and optional facets."""
    start, end = parse_range(from_s, to_s)
    w: list = [Concept.created_at >= start, Concept.created_at < end]

    kinds = [str(k).strip().lower() for k in (entry_kinds or []) if str(k).strip()]
    if kinds:
        w.append(
            exists(
                select(1).where(
                    Lemma.concept_id == Concept.id,
                    Lemma.entry_kind.in_(kinds),
                )
            )
        )

    if cefr_levels:
        w.append(Concept.cefr.in_(list(cefr_levels)))

    if word_types:
        w.append(Concept.word_type.in_(list(word_types)))

    if language_codes:
        langs = [str(c).strip().lower() for c in language_codes if str(c).strip()]
        if langs:
            w.append(
                exists(
                    select(1).where(
                        Lemma.concept_id == Concept.id,
                        Lemma.language_code.in_(langs),
                    )
                )
            )

    if user_id is not None:
        w.append(Concept.user_id == user_id)

    term_q = (term_contains or "").strip()
    if term_q:
        pattern = f"%{term_q}%"
        w.append(
            or_(
                Concept.term.ilike(pattern),
                Concept.description.ilike(pattern),
                Concept.example_sentence.ilike(pattern),
            )
        )

    count_stmt = select(func.count(Concept.id)).where(*w)
    raw_total = session.scalar(count_stmt)
    total = int(raw_total) if raw_total is not None else 0

    lemma_count_expr = (
        select(func.count(Lemma.id))
        .where(Lemma.concept_id == Concept.id)
        .correlate(Concept)
        .scalar_subquery()
        .label("lemma_count")
    )

    stmt = select(Concept, lemma_count_expr).where(*w)

    order_exprs = {
        "id": Concept.id,
        "user_id": Concept.user_id,
        "updated_by_user_id": Concept.updated_by_user_id,
        "term": Concept.term,
        "description": Concept.description,
        "cefr": Concept.cefr,
        "example_sentence": Concept.example_sentence,
        "word_type": Concept.word_type,
        "attribution": Concept.attribution,
        "photo_created_at": Concept.photo_created_at,
        "created_at": Concept.created_at,
        "updated_at": Concept.updated_at,
        "lemma_count": lemma_count_expr,
    }
    col = order_exprs[sort_by]
    order_fn = asc if sort_dir == "asc" else desc
    stmt = stmt.order_by(order_fn(col), order_fn(Concept.id))

    rows = session.exec(stmt.offset(skip).limit(limit)).all()
    out: List[Tuple[Concept, int]] = []
    for concept, lemma_count in rows:
        out.append((concept, int(lemma_count or 0)))
    return out, total
