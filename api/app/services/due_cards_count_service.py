"""Cheap due-card counts that match generate_lesson_concepts.due_cards_count."""
from datetime import datetime

from sqlalchemy import and_, func
from sqlmodel import Session, select

from app.models.models import Lemma, LemmaScript, Script, LanguageScript, UserLemmaScript, User
from app.schemas.filter import FilterConfig
from app.services.filter_service import build_filtered_query
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.lemma_service import validate_language_codes


def _concept_id_column(subquery):
    for key in ("id", "concept_id"):
        col = subquery.c.get(key)
        if col is not None:
            return col
    return None


def get_due_cards_count(session: Session, user_id: int) -> int:
    """Return due-card count for this user (learning language, default filter).

    Same semantics as ``generate_lesson_concepts(..., include_with_user_lemma=True,
    include_without_user_lemma=False).due_cards_count`` without materializing lesson units.
    """
    user = session.get(User, user_id)
    if not user or not user.lang_learning:
        return 0
    try:
        return _count_due_cards(session, user)
    except Exception:
        return 0


def _count_due_cards(session: Session, user: User) -> int:
    learning_language_code = user.lang_learning.lower()
    native_language_code = (user.lang_native or learning_language_code).lower()
    validate_language_codes(session, [learning_language_code, native_language_code])

    filter_config = FilterConfig(user_id=user.id)
    filter_config.visible_languages = ",".join(
        [native_language_code, learning_language_code]
    )

    concept_subquery = build_filtered_query(filter_config).subquery()
    concept_id_col = _concept_id_column(concept_subquery)
    if concept_id_col is None:
        return 0

    language_codes = list(dict.fromkeys([native_language_code, learning_language_code]))
    default_text_subquery = build_default_script_text_subquery(language_codes)
    both_languages_query = (
        select(Lemma.concept_id)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .where(
            Lemma.concept_id.in_(select(concept_id_col).distinct()),  # type: ignore[attr-defined]
            Lemma.language_code.in_(language_codes),
        )
        .group_by(Lemma.concept_id)
    )
    if len(language_codes) > 1:
        both_languages_query = both_languages_query.having(
            func.count(func.distinct(Lemma.language_code)) == len(language_codes)
        )
    both_languages_subq = both_languages_query.subquery()

    allowed_script_ids = [
        int(script_id)
        for script_id in session.exec(
            select(Script.id)
            .join(LanguageScript, LanguageScript.script_id == Script.id)
            .where(
                LanguageScript.language_code == learning_language_code,
                Script.show_in_app == True,  # noqa: E712
            )
        ).all()
    ]
    if not allowed_script_ids:
        return 0

    now = datetime.utcnow()
    count = session.exec(
        select(func.count(func.distinct(UserLemmaScript.id)))
        .select_from(UserLemmaScript)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .join(
            LemmaScript,
            and_(
                LemmaScript.lemma_id == Lemma.id,
                LemmaScript.script_id == UserLemmaScript.script_id,
            ),
        )
        .where(
            UserLemmaScript.user_id == user.id,
            Lemma.language_code == learning_language_code,
            Lemma.concept_id.in_(select(both_languages_subq.c.concept_id)),  # type: ignore[attr-defined]
            UserLemmaScript.script_id.in_(allowed_script_ids),  # type: ignore[attr-defined]
            LemmaScript.text.isnot(None),
            LemmaScript.text != "",
            UserLemmaScript.next_review_at.isnot(None),  # type: ignore[attr-defined]
            UserLemmaScript.next_review_at < now,  # type: ignore[attr-defined]
        )
    ).one()
    return int(count or 0)
