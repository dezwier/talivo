"""Counting helpers of lesson generation: concepts, cards per script, progress elsewhere."""

from sqlalchemy import func, or_
from sqlmodel import Session, select

from app.models.models import Lemma, LemmaScript, UserLemmaScript


def _concept_ids_studied_in_other_languages(
    session: Session,
    user_id: int,
    learning_language_code: str,
    concept_ids: set[int],
) -> set[int]:
    """Concept IDs with real user progress on a lemma in any language other than learning."""
    if not concept_ids:
        return set()
    rows = session.exec(
        select(Lemma.concept_id)
        .distinct()
        .join(UserLemmaScript, UserLemmaScript.lemma_id == Lemma.id)
        .where(
            Lemma.concept_id.in_(concept_ids),  # type: ignore[attr-defined]
            Lemma.language_code != learning_language_code,
            UserLemmaScript.user_id == user_id,
            or_(
                UserLemmaScript.leitner_bin > 0,
                UserLemmaScript.last_review_time.isnot(None),  # type: ignore[attr-defined]
            ),
        )
    ).all()
    return {int(row) for row in rows if row is not None}


def _subquery_id_column(subquery):
    """Best-effort lookup for concept id column on a subquery."""
    for key in ("id", "concept_id"):
        col = subquery.c.get(key)
        if col is not None:
            return col
    return None


def _count_rows(session: Session, subquery) -> int:
    return int(session.exec(select(func.count()).select_from(subquery)).one() or 0)


def _count_script_cards(session: Session, *, concept_ids, language_code: str, script_ids) -> int:
    """Cards of these concepts in one language: one per script with text, as the Leitner bins count them."""
    return int(
        session.exec(
            select(func.count())
            .select_from(LemmaScript)
            .join(Lemma, Lemma.id == LemmaScript.lemma_id)
            .where(
                Lemma.concept_id.in_(concept_ids),  # type: ignore[attr-defined]
                Lemma.language_code == language_code,
                LemmaScript.script_id.in_(script_ids),  # type: ignore[attr-defined]
                LemmaScript.text.isnot(None),
                LemmaScript.text != "",
            )
        ).one()
        or 0
    )
