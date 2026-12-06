"""SQL query builders for user lemma stats summary and Leitner endpoints."""

from collections import defaultdict
from enum import Enum
from typing import Dict, List, Optional

from sqlalchemy import and_
from sqlalchemy.orm import aliased
from sqlmodel import Session, func, select

from app.models.models import (
    Concept,
    LanguageScript,
    Lemma,
    LemmaScript,
    Script,
    UserLemmaScript,
)
from app.services.platform_config import get_leitner_graduation_bin
from app.utils.text_utils import iter_word_tokens


class CardsMadeStrategy(str, Enum):
    """How the "cards made" metric should be computed for a summary endpoint.

    - ``GLOBAL`` — single count of concepts created by the user across all
      languages; same number is reported for every language row, and only
      languages that already have progress rows appear in the response.
      Matches the historical behavior of the public summary endpoint.
    - ``PER_LANGUAGE`` — per-language count of concepts that have a non-empty
      ``lemma_script`` for that language; the response also includes any
      requested visible languages and any languages that show up only in
      cards-made (so a user with cards but no practice still sees the row).
      Matches the historical behavior of the authenticated summary endpoint.
    """

    GLOBAL = "global"
    PER_LANGUAGE = "per_language"


def query_lemma_exercise_stats_per_language(
    session: Session,
    *,
    user_id: int,
    filtered_concept_ids,
    visible_language_codes: List[str],
    default_text_subquery,
):
    """Per-language ``(lemma_count, exercise_count)`` for cards in [bin 1, graduation_bin)."""
    from app.models.models import Exercise as _Exercise

    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
    exercise_alias = aliased(_Exercise)
    graduation_bin = get_leitner_graduation_bin()

    stats_query = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label("lemma_count"),
            func.count(func.distinct(exercise_alias.id)).label("exercise_count"),
        )
        .select_from(lemma_alias)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id,
            ),
        )
        .outerjoin(
            exercise_alias,
            exercise_alias.user_lemma_script_id == user_lemma_alias.id,
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            user_lemma_alias.leitner_bin >= 1,
            user_lemma_alias.leitner_bin < graduation_bin,
        )
    )
    if visible_language_codes:
        stats_query = stats_query.where(
            lemma_alias.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )
    stats_query = stats_query.group_by(lemma_alias.language_code)
    return session.exec(stats_query).all()


def query_lesson_counts_per_language(
    session: Session,
    *,
    user_id: int,
    language_codes: List[str],
) -> Dict[str, int]:
    """Completed lesson count per ``learning_language`` for ``user_id``."""
    from app.models.models import Lesson

    if not language_codes:
        return {}
    lesson_alias = aliased(Lesson)
    lesson_query = (
        select(
            lesson_alias.learning_language,
            func.count(func.distinct(lesson_alias.id)).label("lesson_count"),
        )
        .select_from(lesson_alias)
        .where(
            lesson_alias.user_id == user_id,
            lesson_alias.learning_language.in_(language_codes),  # type: ignore[attr-defined]
            lesson_alias.start_time.isnot(None),
            lesson_alias.end_time.isnot(None),
        )
        .group_by(lesson_alias.learning_language)
    )
    rows = session.exec(lesson_query).all()
    return {row.learning_language: int(row.lesson_count or 0) for row in rows}


def query_unique_words_per_language(
    session: Session,
    *,
    user_id: int,
    filtered_concept_ids,
    visible_language_codes: List[str],
    default_text_subquery,
    bin_min: Optional[int] = None,
    bin_max_exclusive: Optional[int] = None,
) -> Dict[str, int]:
    """Distinct word count among terms in a Leitner bin range, per language.

    Splits each term on whitespace + apostrophes; counts lowercased uniques.
    ``bin_min`` is inclusive; ``bin_max_exclusive`` is exclusive. Omit either
    bound for an open range.
    """
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)

    words_query = (
        select(
            lemma_alias.language_code,
            default_text_subquery.c.default_text.label("term"),
        )
        .select_from(lemma_alias)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id,
            ),
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
        )
    )
    if bin_min is not None:
        words_query = words_query.where(user_lemma_alias.leitner_bin >= bin_min)
    if bin_max_exclusive is not None:
        words_query = words_query.where(user_lemma_alias.leitner_bin < bin_max_exclusive)
    if visible_language_codes:
        words_query = words_query.where(
            lemma_alias.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )

    words_by_language: Dict[str, set] = defaultdict(set)
    for row in session.exec(words_query).all():
        words_by_language[row.language_code].update(iter_word_tokens(row.term))
    return {
        lang_code: len(words_set) for lang_code, words_set in words_by_language.items()
    }


def query_graduated_per_language(
    session: Session,
    *,
    user_id: int,
    filtered_concept_ids,
    visible_language_codes: List[str],
    default_text_subquery,
) -> Dict[str, int]:
    """Per-language count of UserLemmaScript rows with leitner_bin >= graduation_bin."""
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
    graduation_bin = get_leitner_graduation_bin()
    graduated_query = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label("graduated_count"),
        )
        .select_from(lemma_alias)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id,
            ),
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            user_lemma_alias.leitner_bin >= graduation_bin,
        )
    )
    if visible_language_codes:
        graduated_query = graduated_query.where(
            lemma_alias.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )
    graduated_query = graduated_query.group_by(lemma_alias.language_code)
    rows = session.exec(graduated_query).all()
    return {row.language_code: int(row.graduated_count or 0) for row in rows}


def query_cards_made_global(session: Session, user_id: int) -> int:
    """Single count of concepts owned by ``user_id`` (no language breakdown)."""
    concept_alias = aliased(Concept)
    row = session.exec(
        select(func.count(concept_alias.id).label("count"))
        .select_from(concept_alias)
        .where(
            concept_alias.user_id == user_id,
            concept_alias.user_id.isnot(None),
        )
    ).first()
    if isinstance(row, (int, float)):
        return int(row)
    if row is None:
        return 0
    return int(row[0] or 0)


def query_cards_made_per_language(
    session: Session,
    *,
    user_id: int,
    visible_language_codes: List[str],
) -> Dict[str, int]:
    """Per-language count of concepts created by ``user_id`` with a non-empty ``LemmaScript``."""
    concept_alias = aliased(Concept)
    lemma_alias_cards = aliased(Lemma)
    lemma_script_alias_cards = aliased(LemmaScript)
    cards_made_query = (
        select(
            lemma_alias_cards.language_code,
            func.count(func.distinct(concept_alias.id)).label("count"),
        )
        .select_from(concept_alias)
        .join(
            lemma_alias_cards,
            lemma_alias_cards.concept_id == concept_alias.id,
        )
        .join(
            lemma_script_alias_cards,
            lemma_script_alias_cards.lemma_id == lemma_alias_cards.id,
        )
        .where(
            concept_alias.user_id == user_id,
            concept_alias.user_id.isnot(None),
            lemma_script_alias_cards.text.isnot(None),
            lemma_script_alias_cards.text != "",
        )
    )
    if visible_language_codes:
        cards_made_query = cards_made_query.where(
            lemma_alias_cards.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )
    cards_made_query = cards_made_query.group_by(lemma_alias_cards.language_code)
    rows = session.exec(cards_made_query).all()
    return {row.language_code: int(row.count or 0) for row in rows}


def selected_script_ids_subquery(
    *,
    language_code: str,
    learning_script_codes: Optional[List[str]],
):
    """Subquery of ``script_id`` values selected by the filter, or ``None``."""
    selected_script_codes = [
        code.strip().lower()
        for code in (learning_script_codes or [])
        if str(code).strip()
    ]
    if not selected_script_codes:
        return None
    return (
        select(LanguageScript.script_id)
        .join(Script, Script.id == LanguageScript.script_id)
        .where(
            LanguageScript.language_code == language_code,
            func.lower(Script.code).in_(selected_script_codes),  # type: ignore[attr-defined]
        )
    )
