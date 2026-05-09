"""Shared query helpers for user lemma stats endpoints."""

import re
from collections import defaultdict
from datetime import date, datetime
from enum import Enum
from typing import Dict, List, Optional

from sqlalchemy import and_, false, or_
from sqlalchemy.orm import aliased
from sqlalchemy.sql.expression import case
from sqlmodel import Session, func, select

from app.models.models import (
    Concept,
    LanguageScript,
    Lemma,
    LemmaScript,
    Lesson,
    Script,
    UserGrammarReadEvent,
    UserLemmaScript,
)
from app.schemas.filter import StatsLeitnerRequest, StatsSummaryRequest
from app.schemas.user_lemma_script import (
    LanguageStat,
    LeitnerBinData,
    LeitnerDistributionResponse,
    PracticeDailyData,
    SummaryStatsResponse,
)
from app.services.filter_service import build_filtered_query, get_visible_language_codes
from app.services.learning_status_service import parse_selected_learning_statuses
from app.services.lemma_script_service import build_default_script_text_subquery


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


def merge_time_by_language_and_date(
    *,
    session: Session,
    user_id: int,
    visible_language_codes: List[str],
    cutoff_date: date,
) -> Dict[str, List[PracticeDailyData]]:
    language_data_map: Dict[str, Dict[str, int]] = defaultdict(dict)
    cutoff_date_str = cutoff_date.isoformat()
    lesson_alias = aliased(Lesson)
    lesson_practice_date = func.date(lesson_alias.end_time)
    bind = session.get_bind()
    dialect_name = bind.dialect.name if bind is not None else ""
    if dialect_name == "sqlite":
        lesson_minutes_expr = (
            func.strftime("%s", lesson_alias.end_time) - func.strftime("%s", lesson_alias.start_time)
        ) / 60.0
    else:
        lesson_minutes_expr = getattr(func, "extract")("epoch", lesson_alias.end_time - lesson_alias.start_time) / 60
    lesson_time_query = (
        select(
            lesson_alias.learning_language.label("language_code"),
            lesson_practice_date.label("practice_date"),
            func.sum(lesson_minutes_expr).label("count"),
        )
        .select_from(lesson_alias)
        .where(
            lesson_alias.user_id == user_id,
            lesson_alias.end_time.isnot(None),
            lesson_alias.start_time.isnot(None),
            lesson_practice_date >= cutoff_date_str,
        )
    )
    if visible_language_codes:
        lesson_time_query = lesson_time_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
    lesson_time_query = lesson_time_query.group_by(lesson_alias.learning_language, lesson_practice_date)

    for row in session.exec(lesson_time_query).all():
        lang_code = row.language_code
        practice_date = row.practice_date
        if isinstance(practice_date, date):
            date_str = practice_date.isoformat()
        elif isinstance(practice_date, datetime):
            date_str = practice_date.date().isoformat()
        else:
            date_str = str(practice_date)
        language_data_map[lang_code][date_str] = language_data_map[lang_code].get(date_str, 0) + int(
            row.count or 0
        )

    read_event_alias = aliased(UserGrammarReadEvent)
    event_practice_date = func.date(read_event_alias.ended_at)
    article_time_query = (
        select(
            read_event_alias.learning_language.label("language_code"),
            event_practice_date.label("practice_date"),
            func.sum(read_event_alias.duration_seconds / 60).label("count"),
        )
        .select_from(read_event_alias)
        .where(
            read_event_alias.user_id == user_id,
            event_practice_date >= cutoff_date_str,
        )
    )
    if visible_language_codes:
        article_time_query = article_time_query.where(read_event_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
    article_time_query = article_time_query.group_by(
        read_event_alias.learning_language,
        event_practice_date,
    )

    for row in session.exec(article_time_query).all():
        lang_code = row.language_code
        practice_date = row.practice_date
        if isinstance(practice_date, date):
            date_str = practice_date.isoformat()
        elif isinstance(practice_date, datetime):
            date_str = practice_date.date().isoformat()
        else:
            date_str = str(practice_date)
        language_data_map[lang_code][date_str] = language_data_map[lang_code].get(date_str, 0) + int(
            row.count or 0
        )

    return {
        lang_code: [
            PracticeDailyData(date=date_str, count=count)
            for date_str, count in sorted(date_map.items())
        ]
        for lang_code, date_map in sorted(language_data_map.items())
    }


# ---------------------------------------------------------------------------
# Summary endpoint helper
# ---------------------------------------------------------------------------


def _query_lemma_exercise_stats_per_language(
    session: Session,
    *,
    user_id: int,
    filtered_concept_ids,
    visible_language_codes: List[str],
    default_text_subquery,
):
    """Per-language ``(lemma_count, exercise_count)`` for cards in [bin 1, bin 10)."""
    from app.models.models import Exercise as _Exercise

    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
    exercise_alias = aliased(_Exercise)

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
            user_lemma_alias.leitner_bin < 10,
        )
    )
    if visible_language_codes:
        stats_query = stats_query.where(
            lemma_alias.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )
    stats_query = stats_query.group_by(lemma_alias.language_code)
    return session.exec(stats_query).all()


def _query_lesson_counts_per_language(
    session: Session,
    *,
    user_id: int,
    language_codes: List[str],
) -> Dict[str, int]:
    """Completed lesson count per ``learning_language`` for ``user_id``."""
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


def _query_unique_words_per_language(
    session: Session,
    *,
    user_id: int,
    filtered_concept_ids,
    visible_language_codes: List[str],
    default_text_subquery,
    language_codes: List[str],
) -> Dict[str, int]:
    """Distinct word count among graduated terms (bin >= 10), per language.

    Splits each term on whitespace + apostrophes; counts lowercased uniques.
    """
    if not language_codes:
        return {}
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
            user_lemma_alias.leitner_bin >= 10,
        )
    )
    if visible_language_codes:
        words_query = words_query.where(
            lemma_alias.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )

    words_by_language: Dict[str, set] = defaultdict(set)
    for row in session.exec(words_query).all():
        for word in re.split(r"[\s']+", row.term):
            word_trimmed = word.strip().lower()
            if word_trimmed:
                words_by_language[row.language_code].add(word_trimmed)
    return {
        lang_code: len(words_set) for lang_code, words_set in words_by_language.items()
    }


def _query_graduated_per_language(
    session: Session,
    *,
    user_id: int,
    filtered_concept_ids,
    visible_language_codes: List[str],
    default_text_subquery,
) -> Dict[str, int]:
    """Per-language count of UserLemmaScript rows with leitner_bin >= 10."""
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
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
            user_lemma_alias.leitner_bin >= 10,
        )
    )
    if visible_language_codes:
        graduated_query = graduated_query.where(
            lemma_alias.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )
    graduated_query = graduated_query.group_by(lemma_alias.language_code)
    rows = session.exec(graduated_query).all()
    return {row.language_code: int(row.graduated_count or 0) for row in rows}


def _query_cards_made_global(session: Session, user_id: int) -> int:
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


def _query_cards_made_per_language(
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


def build_summary_stats_response(
    session: Session,
    *,
    user_id: int,
    request: StatsSummaryRequest,
    cards_made: CardsMadeStrategy,
) -> SummaryStatsResponse:
    """Assemble a :class:`SummaryStatsResponse` for one user.

    Two callers (public + authenticated) used to duplicate this whole pipeline
    inline; the only behavioral difference is the cards-made strategy and the
    set of languages included in the response (see :class:`CardsMadeStrategy`).
    """
    request.filter_config.user_id = user_id
    visible_language_codes = get_visible_language_codes(request.filter_config)

    concept_query = build_filtered_query(request.filter_config)
    filtered_concept_ids = select(concept_query.subquery().c.id)
    default_text_subquery = build_default_script_text_subquery(
        visible_language_codes or None
    )

    stats_results = _query_lemma_exercise_stats_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
    )
    language_codes_from_stats = [row.language_code for row in stats_results]

    lesson_counts_map = _query_lesson_counts_per_language(
        session, user_id=user_id, language_codes=language_codes_from_stats
    )
    unique_words_map = _query_unique_words_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
        language_codes=language_codes_from_stats,
    )
    graduated_map = _query_graduated_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
    )

    if cards_made is CardsMadeStrategy.GLOBAL:
        cards_made_total = _query_cards_made_global(session, user_id)
        # Only languages that have stats rows make it into the response.
        language_stats = [
            LanguageStat(
                language_code=row.language_code,
                lemma_count=int(row.lemma_count or 0),
                exercise_count=int(row.exercise_count or 0),
                lesson_count=lesson_counts_map.get(row.language_code, 0),
                unique_words_count=unique_words_map.get(row.language_code, 0),
                cards_made=cards_made_total,
                graduated_count=graduated_map.get(row.language_code, 0),
            )
            for row in stats_results
        ]
        return SummaryStatsResponse(language_stats=language_stats)

    # PER_LANGUAGE strategy: include visible_language_codes and cards-made
    # languages even when there are no progress rows yet, so empty languages
    # render as zero rather than missing.
    cards_made_map = _query_cards_made_per_language(
        session, user_id=user_id, visible_language_codes=visible_language_codes
    )

    stats_rows_by_language = {row.language_code: row for row in stats_results}
    response_languages: set[str] = set(stats_rows_by_language.keys())
    if visible_language_codes:
        response_languages.update(visible_language_codes)
    response_languages.update(cards_made_map.keys())

    language_stats = []
    for language_code in sorted(response_languages):
        stats_row = stats_rows_by_language.get(language_code)
        language_stats.append(
            LanguageStat(
                language_code=language_code,
                lemma_count=int((stats_row.lemma_count if stats_row is not None else 0) or 0),
                exercise_count=int(
                    (stats_row.exercise_count if stats_row is not None else 0) or 0
                ),
                lesson_count=lesson_counts_map.get(language_code, 0),
                unique_words_count=unique_words_map.get(language_code, 0),
                cards_made=cards_made_map.get(language_code, 0),
                graduated_count=graduated_map.get(language_code, 0),
            )
        )
    return SummaryStatsResponse(language_stats=language_stats)


# ---------------------------------------------------------------------------
# Leitner distribution helper
# ---------------------------------------------------------------------------


def _selected_script_ids_subquery(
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


def build_leitner_distribution_response(
    session: Session,
    *,
    user_id: int,
    request: StatsLeitnerRequest,
) -> LeitnerDistributionResponse:
    """Assemble a :class:`LeitnerDistributionResponse` for one user/language.

    Mirrors the historical inline implementation in
    ``endpoints.user_lemma_stats.get_leitner_distribution`` exactly: same
    aliases, same join shape, same handling of ``selected_learning_statuses``
    (including the ``false()`` short-circuit when the status list is empty).
    """
    request.filter_config.user_id = user_id

    language_code = request.language_code.lower()
    request.filter_config.visible_languages = language_code

    concept_query = build_filtered_query(request.filter_config)
    filtered_concept_ids = select(concept_query.subquery().c.id)

    selected_script_ids = _selected_script_ids_subquery(
        language_code=language_code,
        learning_script_codes=request.filter_config.learning_script_codes,
    )
    selected_learning_statuses = parse_selected_learning_statuses(
        request.filter_config.learning_status
    )
    default_text_subquery = build_default_script_text_subquery([language_code])

    lemma_alias2 = aliased(Lemma)
    user_lemma_alias2 = aliased(UserLemmaScript)
    current_time = datetime.utcnow()

    distribution_query = (
        select(
            func.coalesce(user_lemma_alias2.leitner_bin, 0).label("leitner_bin"),
            func.count(lemma_alias2.id).label("count"),
            func.sum(
                case(
                    (
                        and_(
                            user_lemma_alias2.next_review_at.isnot(None),
                            user_lemma_alias2.next_review_at <= current_time,
                        ),
                        1,
                    ),
                    else_=0,
                )
            ).label("count_due"),
            func.sum(
                case(
                    (
                        or_(
                            user_lemma_alias2.next_review_at.is_(None),
                            user_lemma_alias2.next_review_at > current_time,
                        ),
                        1,
                    ),
                    else_=0,
                )
            ).label("count_not_due"),
        )
        .select_from(lemma_alias2)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias2.id)
        .outerjoin(
            user_lemma_alias2,
            and_(
                user_lemma_alias2.lemma_id == lemma_alias2.id,
                user_lemma_alias2.user_id == user_id,
            ),
        )
        .where(
            lemma_alias2.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            lemma_alias2.language_code == language_code,
        )
        .group_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
        .order_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
    )
    if selected_script_ids is not None:
        distribution_query = distribution_query.where(
            user_lemma_alias2.script_id.in_(selected_script_ids)
        )
    if selected_learning_statuses is not None:
        status_conditions = []
        if "new" in selected_learning_statuses:
            status_conditions.append(
                or_(
                    user_lemma_alias2.id.is_(None),
                    and_(
                        user_lemma_alias2.leitner_bin == 0,
                        user_lemma_alias2.last_review_time.is_(None),
                        user_lemma_alias2.next_review_at.is_(None),
                    ),
                )
            )
        if "due" in selected_learning_statuses:
            status_conditions.append(
                and_(
                    user_lemma_alias2.next_review_at.isnot(None),
                    user_lemma_alias2.next_review_at <= current_time,
                )
            )
        if "practiced" in selected_learning_statuses:
            status_conditions.append(
                and_(
                    user_lemma_alias2.leitner_bin >= 1,
                    user_lemma_alias2.leitner_bin < 10,
                )
            )
        if "graduated" in selected_learning_statuses:
            status_conditions.append(user_lemma_alias2.leitner_bin >= 10)
        if status_conditions:
            distribution_query = distribution_query.where(or_(*status_conditions))
        else:
            distribution_query = distribution_query.where(false())

    distribution_rows = session.exec(distribution_query).all()
    distribution = [
        LeitnerBinData(
            bin=row.leitner_bin,
            count=row.count,
            count_due=int(row.count_due or 0),
            count_not_due=int(row.count_not_due or 0),
        )
        for row in distribution_rows
    ]

    if (
        selected_learning_statuses is not None
        and "new" not in selected_learning_statuses
    ):
        new_concepts_count = 0
    else:
        new_row_condition = or_(
            UserLemmaScript.id.is_(None),  # type: ignore[attr-defined]
            and_(
                UserLemmaScript.leitner_bin == 0,
                UserLemmaScript.last_review_time.is_(None),  # type: ignore[attr-defined]
                UserLemmaScript.next_review_at.is_(None),  # type: ignore[attr-defined]
            ),
        )
        new_concepts_count_query = (
            select(func.count())
            .select_from(LemmaScript)
            .join(Lemma, Lemma.id == LemmaScript.lemma_id)
            .join(
                LanguageScript,
                and_(
                    LanguageScript.language_code == Lemma.language_code,
                    LanguageScript.script_id == LemmaScript.script_id,
                ),
            )
            .outerjoin(
                UserLemmaScript,
                and_(
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.lemma_id == LemmaScript.lemma_id,
                    UserLemmaScript.script_id == LemmaScript.script_id,
                ),
            )
            .where(
                Lemma.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                Lemma.language_code == language_code,
                LemmaScript.text.isnot(None),
                LemmaScript.text != "",
                new_row_condition,
            )
        )
        if selected_script_ids is not None:
            new_concepts_count_query = new_concepts_count_query.where(
                LemmaScript.script_id.in_(selected_script_ids)
            )
        new_concepts_count = session.exec(new_concepts_count_query).one() or 0

    first_next_review_query = (
        select(func.min(user_lemma_alias2.next_review_at))
        .select_from(lemma_alias2)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias2.id)
        .join(
            user_lemma_alias2,
            and_(
                user_lemma_alias2.lemma_id == lemma_alias2.id,
                user_lemma_alias2.user_id == user_id,
            ),
        )
        .where(
            lemma_alias2.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            lemma_alias2.language_code == language_code,
            user_lemma_alias2.next_review_at.isnot(None),
        )
    )
    if selected_script_ids is not None:
        first_next_review_query = first_next_review_query.where(
            user_lemma_alias2.script_id.in_(selected_script_ids)
        )
    if selected_learning_statuses is not None:
        first_next_status_conditions = []
        if "due" in selected_learning_statuses:
            first_next_status_conditions.append(
                and_(
                    user_lemma_alias2.next_review_at.isnot(None),
                    user_lemma_alias2.next_review_at <= current_time,
                )
            )
        if "practiced" in selected_learning_statuses:
            first_next_status_conditions.append(
                and_(
                    user_lemma_alias2.leitner_bin >= 1,
                    user_lemma_alias2.leitner_bin < 10,
                )
            )
        if "graduated" in selected_learning_statuses:
            first_next_status_conditions.append(user_lemma_alias2.leitner_bin >= 10)
        if first_next_status_conditions:
            first_next_review_query = first_next_review_query.where(
                or_(*first_next_status_conditions)
            )
        else:
            first_next_review_query = first_next_review_query.where(false())
    first_next_review_at = session.exec(first_next_review_query).one()

    return LeitnerDistributionResponse(
        language_code=language_code,
        distribution=distribution,
        new_concepts_count=new_concepts_count,
        first_next_review_at=first_next_review_at,
    )
