"""Per-language practiced lemma counts for user-lemma stats endpoints."""

from typing import Dict

from sqlmodel import Session, func, select

from app.models.models import Lemma, UserLemmaScript

__all__ = ["build_language_activity_counts"]


def build_language_activity_counts(session: Session, *, user_id: int) -> Dict[str, int]:
    """Count user_lemma_script rows with leitner_bin >= 1 grouped by language."""
    activity_query = (
        select(
            Lemma.language_code,
            func.count(UserLemmaScript.id).label("count"),
        )
        .select_from(UserLemmaScript)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .where(
            UserLemmaScript.user_id == user_id,
            UserLemmaScript.leitner_bin >= 1,
        )
        .group_by(Lemma.language_code)
    )
    results = session.exec(activity_query).all()
    return {row.language_code: int(row.count or 0) for row in results}
