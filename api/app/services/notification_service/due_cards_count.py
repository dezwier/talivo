"""Cheap due-card counts that match generate_lesson_concepts.due_cards_count."""
from datetime import datetime

from sqlalchemy import and_, case, func, or_
from sqlmodel import Session, select

from app.models.enums import CardKind
from app.models.models import Concept, LanguageScript, Lemma, LemmaScript, Script, User, UserLemmaScript
from app.schemas.filter import FilterConfig
from app.services.filter_service.queries import build_filtered_query
from app.services.filter_service.visibility import concept_dictionary_visible_for_user
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.lemma_service.service import validate_language_codes
from app.services.pack_view import pack_language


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
    return sum(get_due_cards_by_kind(session, user_id).values())


def get_due_cards_by_kind(session: Session, user_id: int) -> dict[CardKind, int]:
    """``get_due_cards_count`` split over the words and the sentences subject."""
    counts = dict.fromkeys(CardKind, 0)
    user = session.get(User, user_id)
    if not user or not user.lang_learning:
        return counts
    try:
        return counts | _count_due_cards(session, user)
    except Exception:
        return counts


def _count_due_cards(session: Session, user: User) -> dict[CardKind, int]:
    learning_language_code = user.lang_learning.lower()
    native_language_code = (user.lang_native or learning_language_code).lower()
    validate_language_codes(session, [learning_language_code, native_language_code])

    filter_config = FilterConfig(user_id=user.id, learning_language=learning_language_code)
    filter_config.visible_languages = ",".join(
        [native_language_code, learning_language_code]
    )

    concept_subquery = build_filtered_query(filter_config).subquery()
    concept_id_col = _concept_id_column(concept_subquery)
    if concept_id_col is None:
        return {}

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
        return {}

    now = datetime.utcnow()
    rows = session.exec(
        select(Concept.kind, func.count(func.distinct(UserLemmaScript.id)))
        .select_from(UserLemmaScript)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .join(Concept, Concept.id == Lemma.concept_id)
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
        .group_by(Concept.kind)
    ).all()
    return {CardKind(kind): int(count) for kind, count in rows}


def get_due_cards_counts_batch(session: Session) -> dict[int, int]:
    """Due-card counts for every user with a learning language, in one grouped query.

    Semantics match ``get_due_cards_count`` / lesson generation. Users with a
    learning language and no due rows are present with count 0.
    """
    users = session.exec(
        select(User).where(
            User.lang_learning.isnot(None),  # type: ignore[union-attr]
            User.lang_learning != "",
        )
    ).all()
    counts = {int(user.id): 0 for user in users if user.id is not None}
    if not counts:
        return counts

    now = datetime.utcnow()
    default_text = build_default_script_text_subquery()
    native_code = func.lower(func.coalesce(User.lang_native, User.lang_learning))
    learning_code = func.lower(User.lang_learning)
    expected_lang_count = case((native_code == learning_code, 1), else_=2)
    both_lang_count = (
        select(func.count(func.distinct(default_text.c.language_code)))
        .where(
            default_text.c.concept_id == Lemma.concept_id,
            or_(
                default_text.c.language_code == native_code,
                default_text.c.language_code == learning_code,
            ),
        )
        .correlate(Lemma, User)
        .scalar_subquery()
    )

    rows = session.exec(
        select(
            UserLemmaScript.user_id,
            func.count(func.distinct(UserLemmaScript.id)),
        )
        .select_from(UserLemmaScript)
        .join(User, User.id == UserLemmaScript.user_id)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .join(Concept, Concept.id == Lemma.concept_id)
        .join(
            LemmaScript,
            and_(
                LemmaScript.lemma_id == Lemma.id,
                LemmaScript.script_id == UserLemmaScript.script_id,
            ),
        )
        .join(Script, Script.id == UserLemmaScript.script_id)
        .join(
            LanguageScript,
            and_(
                LanguageScript.script_id == Script.id,
                LanguageScript.language_code == learning_code,
            ),
        )
        .where(
            User.lang_learning.isnot(None),  # type: ignore[union-attr]
            User.lang_learning != "",
            Lemma.language_code == learning_code,
            Script.show_in_app == True,  # noqa: E712
            LemmaScript.text.isnot(None),
            LemmaScript.text != "",
            UserLemmaScript.next_review_at.isnot(None),  # type: ignore[attr-defined]
            UserLemmaScript.next_review_at < now,  # type: ignore[attr-defined]
            concept_dictionary_visible_for_user(UserLemmaScript.user_id),
            both_lang_count == expected_lang_count,
        )
        .group_by(UserLemmaScript.user_id)
    ).all()
    for user_id, count in rows:
        counts[int(user_id)] = int(count or 0)
    # The grouped query reads the shared pack order. Learners of a language with its own order
    # (services/pack_view.py) are counted one by one, as their lessons see their cards.
    for user in users:
        if user.id is not None and pack_language(user.lang_learning) is not None:
            counts[int(user.id)] = get_due_cards_count(session, int(user.id))
    return counts
