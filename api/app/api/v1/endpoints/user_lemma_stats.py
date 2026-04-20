"""
User lemma-script statistics endpoints.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select, func
from sqlalchemy import and_, or_, false
from sqlalchemy.sql.expression import case
from sqlalchemy.orm import aliased
from typing import Dict, List, Optional
from datetime import date, datetime, timedelta
import logging
import re
from collections import defaultdict

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import (
    Lemma,
    LemmaScript,
    LanguageScript,
    Script,
    UserLemmaScript,
    Exercise,
    User,
    Lesson,
    Concept,
    UserGrammarReadEvent,
)
from app.schemas.user_lemma_script import (
    SummaryStatsResponse,
    LanguageStat,
    LeitnerDistributionResponse,
    LeitnerBinData,
    PracticeDailyResponse,
    LanguagePracticeData,
    PracticeDailyData
)
from app.schemas.filter import StatsSummaryRequest, StatsLeitnerRequest, StatsExercisesDailyRequest
from app.services.filter_service import build_filtered_query, get_visible_language_codes
from app.services.lemma_script_service import build_default_script_text_subquery

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/user-lemma-stats", tags=["user-lemma-script-stats"])


def _parse_selected_learning_statuses(learning_status: Optional[str]) -> Optional[set[str]]:
    if not learning_status:
        return None
    allowed = {'new', 'due', 'practiced', 'graduated'}
    selected = {
        token.strip().lower()
        for token in learning_status.split(',')
        if token and token.strip()
    }
    selected = {token for token in selected if token in allowed}
    if not selected or selected == allowed:
        return None
    return selected


def _merge_time_by_language_and_date(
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
            func.strftime('%s', lesson_alias.end_time) -
            func.strftime('%s', lesson_alias.start_time)
        ) / 60.0
    else:
        lesson_minutes_expr = func.extract('epoch', lesson_alias.end_time - lesson_alias.start_time) / 60
    lesson_time_query = (
        select(
            lesson_alias.learning_language.label('language_code'),
            lesson_practice_date.label('practice_date'),
            func.sum(lesson_minutes_expr).label('count')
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
    lesson_time_query = lesson_time_query.group_by(
        lesson_alias.learning_language,
        lesson_practice_date
    )

    for row in session.exec(lesson_time_query).all():
        lang_code = row.language_code
        practice_date = row.practice_date
        if isinstance(practice_date, date):
            date_str = practice_date.isoformat()
        elif isinstance(practice_date, datetime):
            date_str = practice_date.date().isoformat()
        else:
            date_str = str(practice_date)
        language_data_map[lang_code][date_str] = language_data_map[lang_code].get(date_str, 0) + int(row.count or 0)

    read_event_alias = aliased(UserGrammarReadEvent)
    event_practice_date = func.date(read_event_alias.ended_at)
    article_time_query = (
        select(
            read_event_alias.learning_language.label('language_code'),
            event_practice_date.label('practice_date'),
            func.sum(read_event_alias.duration_seconds / 60).label('count')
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
        event_practice_date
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
        language_data_map[lang_code][date_str] = language_data_map[lang_code].get(date_str, 0) + int(row.count or 0)

    return {
        lang_code: [
            PracticeDailyData(date=date_str, count=count)
            for date_str, count in sorted(date_map.items())
        ]
        for lang_code, date_map in sorted(language_data_map.items())
    }


@router.post("/public/{user_id}/summary", response_model=SummaryStatsResponse)
async def get_public_user_summary_stats(
    user_id: int,
    request: StatsSummaryRequest,
    session: Session = Depends(get_session)
):
    """
    Get public summary statistics for a specific user (for community features).
    
    Returns lemma counts and exercise counts per language, filtered by the same
    criteria as the dictionary/learn features. This endpoint allows viewing other users' statistics.
    """
    # Use the provided user_id (no authentication required for public stats)
    request.filter_config.user_id = user_id
    
    # Get visible language codes for later use
    visible_language_codes = get_visible_language_codes(request.filter_config)
    
    # Build filtered concept query using FilterConfig
    concept_query = build_filtered_query(request.filter_config)
    
    # Get filtered concept IDs
    filtered_concept_ids_subquery = concept_query.subquery()
    filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
    # Query: Get lemma counts and exercise counts per language
    # Join: Concept -> Lemma -> UserLemmaScript -> Exercise
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
    exercise_alias = aliased(Exercise)
    default_text_subquery = build_default_script_text_subquery(visible_language_codes or None)
    
    stats_query = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label('lemma_count'),
            func.count(func.distinct(exercise_alias.id)).label('exercise_count')
        )
        .select_from(lemma_alias)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id
            )
        )
        .outerjoin(
            exercise_alias,
            exercise_alias.user_lemma_script_id == user_lemma_alias.id
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            user_lemma_alias.leitner_bin >= 1,
            user_lemma_alias.leitner_bin < 10,
        )
    )
    
    # Apply visible languages filter if provided
    if visible_language_codes:
        stats_query = stats_query.where(lemma_alias.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
    
    stats_query = stats_query.group_by(lemma_alias.language_code)
    
    # Execute query
    results = session.exec(stats_query).all()
    
    # Query: Get lesson counts per language
    lesson_alias = aliased(Lesson)
    language_codes_from_results = [row.language_code for row in results]
    
    lesson_counts_map: Dict[str, int] = {}
    if language_codes_from_results:
        lesson_query = (
            select(
                lesson_alias.learning_language,
                func.count(func.distinct(lesson_alias.id)).label('lesson_count'),
            )
            .select_from(lesson_alias)
            .where(
                lesson_alias.user_id == user_id,
                lesson_alias.learning_language.in_(language_codes_from_results),  # type: ignore[attr-defined]
                lesson_alias.start_time.isnot(None),
                lesson_alias.end_time.isnot(None)
            )
            .group_by(lesson_alias.learning_language)
        )
        
        lesson_results = session.exec(lesson_query).all()
        lesson_counts_map = {
            row.learning_language: int(row.lesson_count or 0) for row in lesson_results
        }
    
    # Query: Get unique words count per language (only from graduated phrases: bin >= 10)
    unique_words_map: Dict[str, int] = {}
    if language_codes_from_results:
        words_query = (
            select(
                lemma_alias.language_code,
                default_text_subquery.c.default_text.label("term")
            )
            .select_from(lemma_alias)
            .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
            .join(
                user_lemma_alias,
                and_(
                    user_lemma_alias.lemma_id == lemma_alias.id,
                    user_lemma_alias.user_id == user_id
                )
            )
            .where(
                lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                user_lemma_alias.leitner_bin >= 10
            )
        )
        
        if visible_language_codes:
            words_query = words_query.where(lemma_alias.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        words_results = session.exec(words_query).all()
        
        words_by_language: Dict[str, set] = defaultdict(set)
        
        for row in words_results:
            lang_code = row.language_code
            term = row.term
            
            words = re.split(r"[\s']+", term)
            
            for word in words:
                word_trimmed = word.strip().lower()
                if word_trimmed:
                    words_by_language[lang_code].add(word_trimmed)
        
        unique_words_map = {
            lang_code: len(words_set)
            for lang_code, words_set in words_by_language.items()
        }
    
    # Query: Cards made = count of concepts created by this user (concept table only)
    concept_alias = aliased(Concept)
    cards_made_count_query = (
        select(func.count(concept_alias.id).label('count'))
        .select_from(concept_alias)
        .where(
            concept_alias.user_id == user_id,
            concept_alias.user_id.isnot(None)
        )
    )
    cards_made_row = session.exec(cards_made_count_query).first()
    cards_made_total_val = (
        int(cards_made_row) if isinstance(cards_made_row, (int, float)) else (int(cards_made_row[0]) if cards_made_row is not None else 0)
    )
    
    # Query: Graduated count per language (user_lemma_script rows with leitner_bin >= 10)
    graduated_query = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label('graduated_count')
        )
        .select_from(lemma_alias)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id
            )
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            user_lemma_alias.leitner_bin >= 10
        )
    )
    if visible_language_codes:
        graduated_query = graduated_query.where(lemma_alias.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
    graduated_query = graduated_query.group_by(lemma_alias.language_code)
    graduated_results = session.exec(graduated_query).all()
    graduated_map = {row.language_code: int(row.graduated_count or 0) for row in graduated_results}
    
    # Build response (coerce all numerics to int for JSON serialization)
    language_stats = [
        LanguageStat(
            language_code=row.language_code,
            lemma_count=int(row.lemma_count or 0),
            exercise_count=int(row.exercise_count or 0),
            lesson_count=lesson_counts_map.get(row.language_code, 0),
            unique_words_count=unique_words_map.get(row.language_code, 0),
            cards_made=cards_made_total_val,
            graduated_count=graduated_map.get(row.language_code, 0)
        )
        for row in results
    ]
    
    return SummaryStatsResponse(language_stats=language_stats)


@router.post("/public/{user_id}/exercises-daily", response_model=PracticeDailyResponse)
async def get_public_user_exercises_daily(
    user_id: int,
    request: StatsExercisesDailyRequest,
    session: Session = Depends(get_session)
):
    """
    Get public practice data per language per day for a specific user (for community features).
    
    Returns minutes spent per language per day (calendar uses time only).
    """
    # Use the provided user_id (no authentication required for public stats)
    request.filter_config.user_id = user_id
    
    # Calendar uses time (minutes per language per day)
    if request.metric_type != "time":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="metric_type must be 'time'"
        )
    
    visible_language_codes = get_visible_language_codes(request.filter_config)

    # Limit date range to reduce payload and query time (calendar needs ~1 year)
    days_back = request.days_back if request.days_back is not None else 365
    cutoff_date = date.today() - timedelta(days=days_back)
    language_data_map = _merge_time_by_language_and_date(
        session=session,
        user_id=user_id,
        visible_language_codes=visible_language_codes,
        cutoff_date=cutoff_date,
    )

    language_data = [
        LanguagePracticeData(
            language_code=lang_code,
            daily_data=daily_data
        )
        for lang_code, daily_data in sorted(language_data_map.items())
    ]

    return PracticeDailyResponse(language_data=language_data)


@router.post("/summary", response_model=SummaryStatsResponse)
async def get_language_summary_stats(
    request: StatsSummaryRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Get summary statistics for all languages.
    
    Returns lemma counts and exercise counts per language, filtered by the same
    criteria as the dictionary/learn features.
    """
    # Use authenticated user's ID (override any user_id in filter_config for security)
    user_id = current_user.id
    request.filter_config.user_id = user_id
    
    # Get visible language codes for later use
    visible_language_codes = get_visible_language_codes(request.filter_config)
    
    # Build filtered concept query using FilterConfig
    concept_query = build_filtered_query(request.filter_config)
    
    # Get filtered concept IDs
    filtered_concept_ids_subquery = concept_query.subquery()
    filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
    # Query: Get lemma counts and exercise counts per language
    # Join: Concept -> Lemma -> UserLemmaScript -> Exercise
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
    exercise_alias = aliased(Exercise)
    default_text_subquery = build_default_script_text_subquery(visible_language_codes or None)
    
    stats_query = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label('lemma_count'),
            func.count(func.distinct(exercise_alias.id)).label('exercise_count')
        )
        .select_from(lemma_alias)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id
            )
        )
        .outerjoin(
            exercise_alias,
            exercise_alias.user_lemma_script_id == user_lemma_alias.id
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            user_lemma_alias.leitner_bin >= 1,
            user_lemma_alias.leitner_bin < 10,
        )
    )
    
    # Apply visible languages filter if provided
    if visible_language_codes:
        stats_query = stats_query.where(lemma_alias.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
    
    stats_query = stats_query.group_by(lemma_alias.language_code)
    
    # Execute query
    results = session.exec(stats_query).all()
    
    # Query: Get lesson counts per language
    # Join: Lesson -> filter by learning_language matching lemma language_code
    lesson_alias = aliased(Lesson)
    
    # Get all language codes from results
    language_codes_from_results = [row.language_code for row in results]
    
    lesson_counts_map: Dict[str, int] = {}
    if language_codes_from_results:
        lesson_query = (
            select(
                lesson_alias.learning_language,
                func.count(func.distinct(lesson_alias.id)).label('lesson_count'),
            )
            .select_from(lesson_alias)
            .where(
                lesson_alias.user_id == user_id,
                lesson_alias.learning_language.in_(language_codes_from_results),  # type: ignore[attr-defined]
                lesson_alias.start_time.isnot(None),
                lesson_alias.end_time.isnot(None)
            )
            .group_by(lesson_alias.learning_language)
        )
        
        lesson_results = session.exec(lesson_query).all()
        lesson_counts_map = {
            row.learning_language: int(row.lesson_count or 0) for row in lesson_results
        }
    
    # Query: Get unique words count per language (only from graduated phrases: bin >= 10).
    # Fetches all graduated lemma terms and counts distinct words in Python; can be slow for
    # users with many graduated items. Consider DB-side counting or caching if needed.
    unique_words_map: Dict[str, int] = {}
    if language_codes_from_results:
        # Get all lemma terms for the user (graduated only)
        words_query = (
            select(
                lemma_alias.language_code,
                default_text_subquery.c.default_text.label("term")
            )
            .select_from(lemma_alias)
            .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
            .join(
                user_lemma_alias,
                and_(
                    user_lemma_alias.lemma_id == lemma_alias.id,
                    user_lemma_alias.user_id == user_id
                )
            )
            .where(
                lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                user_lemma_alias.leitner_bin >= 10
            )
        )
        
        # Apply visible languages filter if provided
        if visible_language_codes:
            words_query = words_query.where(lemma_alias.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        words_results = session.exec(words_query).all()
        
        # Process words: split terms and count distinct words per language
        words_by_language: Dict[str, set] = defaultdict(set)
        
        for row in words_results:
            lang_code = row.language_code
            term = row.term
            
            # Split term by spaces and apostrophes
            words = re.split(r"[\s']+", term)
            
            # Add non-empty words (lowercased) to the set for this language
            for word in words:
                word_trimmed = word.strip().lower()
                if word_trimmed:
                    words_by_language[lang_code].add(word_trimmed)
        
        # Count unique words per language
        unique_words_map = {
            lang_code: len(words_set)
            for lang_code, words_set in words_by_language.items()
        }
    
    # Query: Cards made per language = concepts created by this user that have a non-empty lemma_script in that language.
    concept_alias_summary = aliased(Concept)
    lemma_alias_cards = aliased(Lemma)
    lemma_script_alias_cards = aliased(LemmaScript)
    cards_made_query_auth = (
        select(
            lemma_alias_cards.language_code,
            func.count(func.distinct(concept_alias_summary.id)).label('count'),
        )
        .select_from(concept_alias_summary)
        .join(
            lemma_alias_cards,
            lemma_alias_cards.concept_id == concept_alias_summary.id,
        )
        .join(
            lemma_script_alias_cards,
            lemma_script_alias_cards.lemma_id == lemma_alias_cards.id,
        )
        .where(
            concept_alias_summary.user_id == user_id,
            concept_alias_summary.user_id.isnot(None),
            lemma_script_alias_cards.text.isnot(None),
            lemma_script_alias_cards.text != "",
        )
    )
    if visible_language_codes:
        cards_made_query_auth = cards_made_query_auth.where(
            lemma_alias_cards.language_code.in_(visible_language_codes)  # type: ignore[attr-defined]
        )
    cards_made_query_auth = cards_made_query_auth.group_by(lemma_alias_cards.language_code)
    cards_made_results_auth = session.exec(cards_made_query_auth).all()
    cards_made_map_auth = {
        row.language_code: int(row.count or 0)
        for row in cards_made_results_auth
    }
    
    # Query: Graduated count per language (user_lemma_script rows with leitner_bin >= 10)
    graduated_query_auth = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label('graduated_count')
        )
        .select_from(lemma_alias)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id
            )
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            user_lemma_alias.leitner_bin >= 10
        )
    )
    if visible_language_codes:
        graduated_query_auth = graduated_query_auth.where(lemma_alias.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
    graduated_query_auth = graduated_query_auth.group_by(lemma_alias.language_code)
    graduated_results_auth = session.exec(graduated_query_auth).all()
    graduated_map_auth = {row.language_code: int(row.graduated_count or 0) for row in graduated_results_auth}
    
    # Build response (coerce all numerics to int for JSON serialization).
    # Include requested visible languages even when there are no progress rows yet.
    stats_rows_by_language = {row.language_code: row for row in results}
    response_languages = set(stats_rows_by_language.keys())
    if visible_language_codes:
        response_languages.update(visible_language_codes)
    response_languages.update(cards_made_map_auth.keys())

    language_stats = [
        LanguageStat(
            language_code=language_code,
            lemma_count=int((stats_rows_by_language.get(language_code).lemma_count if stats_rows_by_language.get(language_code) is not None else 0) or 0),
            exercise_count=int((stats_rows_by_language.get(language_code).exercise_count if stats_rows_by_language.get(language_code) is not None else 0) or 0),
            lesson_count=lesson_counts_map.get(language_code, 0),
            unique_words_count=unique_words_map.get(language_code, 0),
            cards_made=cards_made_map_auth.get(language_code, 0),
            graduated_count=graduated_map_auth.get(language_code, 0)
        )
        for language_code in sorted(response_languages)
    ]
    
    return SummaryStatsResponse(language_stats=language_stats)


@router.post("/leitner-distribution", response_model=LeitnerDistributionResponse)
async def get_leitner_distribution(
    request: StatsLeitnerRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Get Leitner bin distribution for a specific language.
    
    Returns the distribution of user_lemma_script rows across Leitner bins (dynamically inferred
    from actual data, not hardcoded to 0-5).
    """
    # Use authenticated user's ID (override any user_id in filter_config for security)
    user_id = current_user.id
    request.filter_config.user_id = user_id
    
    # Normalize language code
    language_code = request.language_code.lower()
    
    # Update filter_config with language_code
    request.filter_config.visible_languages = language_code
    
    # Build filtered concept query using FilterConfig
    concept_query = build_filtered_query(request.filter_config)
    
    # Get filtered concept IDs
    filtered_concept_ids_subquery = concept_query.subquery()
    filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
    selected_script_codes = [
        code.strip().lower()
        for code in (request.filter_config.learning_script_codes or [])
        if str(code).strip()
    ]
    selected_script_ids = None
    if selected_script_codes:
        selected_script_ids = (
            select(LanguageScript.script_id)
            .join(Script, Script.id == LanguageScript.script_id)
            .where(
                LanguageScript.language_code == language_code,
                func.lower(Script.code).in_(selected_script_codes),  # type: ignore[attr-defined]
            )
        )
    selected_learning_statuses = _parse_selected_learning_statuses(
        request.filter_config.learning_status
    )
    default_text_subquery = build_default_script_text_subquery([language_code])
    
    # Query: Get Leitner bin distribution
    # Join: Concept -> Lemma(default-script filtered) -> UserLemmaScript (left join)
    # Missing user rows are treated as bin 0 ("new").
    # Split counts by review status (due vs not due)
    lemma_alias2 = aliased(Lemma)
    user_lemma_alias2 = aliased(UserLemmaScript)
    current_time = datetime.utcnow()
    
    distribution_query = (
        select(
            func.coalesce(user_lemma_alias2.leitner_bin, 0).label('leitner_bin'),
            func.count(lemma_alias2.id).label('count'),
            func.sum(
                case(
                    (
                        and_(
                            user_lemma_alias2.next_review_at.isnot(None),
                            user_lemma_alias2.next_review_at <= current_time
                        ),
                        1
                    ),
                    else_=0
                )
            ).label('count_due'),
            func.sum(
                case(
                    (
                        or_(
                            user_lemma_alias2.next_review_at.is_(None),
                            user_lemma_alias2.next_review_at > current_time
                        ),
                        1
                    ),
                    else_=0
                )
            ).label('count_not_due')
        )
        .select_from(lemma_alias2)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias2.id)
        .outerjoin(
            user_lemma_alias2,
            and_(
                user_lemma_alias2.lemma_id == lemma_alias2.id,
                user_lemma_alias2.user_id == user_id
            )
        )
        .where(
            lemma_alias2.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            lemma_alias2.language_code == language_code,
        )
        .group_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
        .order_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
    )
    if selected_script_ids is not None:
        distribution_query = distribution_query.where(user_lemma_alias2.script_id.in_(selected_script_ids))
    if selected_learning_statuses is not None:
        status_conditions = []
        if 'new' in selected_learning_statuses:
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
        if 'due' in selected_learning_statuses:
            status_conditions.append(
                and_(
                    user_lemma_alias2.next_review_at.isnot(None),
                    user_lemma_alias2.next_review_at <= current_time
                )
            )
        if 'practiced' in selected_learning_statuses:
            status_conditions.append(
                and_(
                    user_lemma_alias2.leitner_bin >= 1,
                    user_lemma_alias2.leitner_bin < 10
                )
            )
        if 'graduated' in selected_learning_statuses:
            status_conditions.append(user_lemma_alias2.leitner_bin >= 10)
        if status_conditions:
            distribution_query = distribution_query.where(or_(*status_conditions))
        else:
            distribution_query = distribution_query.where(false())
    
    # Execute query
    results = session.exec(distribution_query).all()
    
    # Build response - dynamically infer bins from data
    distribution = [
        LeitnerBinData(
            bin=row.leitner_bin,
            count=row.count,
            count_due=int(row.count_due or 0),
            count_not_due=int(row.count_not_due or 0)
        )
        for row in results
    ]
    
    # Count new script units (lemma_script rows with text and no user_lemma_script yet) for this language.
    if selected_learning_statuses is not None and 'new' not in selected_learning_statuses:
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
            new_concepts_count_query = new_concepts_count_query.where(LemmaScript.script_id.in_(selected_script_ids))
        new_concepts_count = session.exec(new_concepts_count_query).one() or 0

    # Earliest next_review_at among all lemmas (due or not). If that time is <= now, cards are due → show "Now".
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
        first_next_review_query = first_next_review_query.where(user_lemma_alias2.script_id.in_(selected_script_ids))
    if selected_learning_statuses is not None:
        first_next_status_conditions = []
        if 'due' in selected_learning_statuses:
            first_next_status_conditions.append(
                and_(
                    user_lemma_alias2.next_review_at.isnot(None),
                    user_lemma_alias2.next_review_at <= current_time
                )
            )
        if 'practiced' in selected_learning_statuses:
            first_next_status_conditions.append(
                and_(
                    user_lemma_alias2.leitner_bin >= 1,
                    user_lemma_alias2.leitner_bin < 10
                )
            )
        if 'graduated' in selected_learning_statuses:
            first_next_status_conditions.append(user_lemma_alias2.leitner_bin >= 10)
        if first_next_status_conditions:
            first_next_review_query = first_next_review_query.where(or_(*first_next_status_conditions))
        else:
            first_next_review_query = first_next_review_query.where(false())
    first_next_review_at = session.exec(first_next_review_query).one()

    return LeitnerDistributionResponse(
        language_code=language_code,
        distribution=distribution,
        new_concepts_count=new_concepts_count,
        first_next_review_at=first_next_review_at,
    )


@router.post("/exercises-daily", response_model=PracticeDailyResponse)
async def get_exercises_daily(
    request: StatsExercisesDailyRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Get practice data per language per day.
    
    Returns minutes spent per language per day (calendar uses time only).
    """
    # Use authenticated user's ID (override any user_id in filter_config for security)
    user_id = current_user.id
    request.filter_config.user_id = user_id
    
    # Calendar uses time (minutes per language per day)
    if request.metric_type != "time":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="metric_type must be 'time'"
        )
    
    visible_language_codes = get_visible_language_codes(request.filter_config)

    days_back = request.days_back if request.days_back is not None else 365
    cutoff_date = date.today() - timedelta(days=days_back)
    language_data_map = _merge_time_by_language_and_date(
        session=session,
        user_id=user_id,
        visible_language_codes=visible_language_codes,
        cutoff_date=cutoff_date,
    )

    # Build response
    language_data = [
        LanguagePracticeData(
            language_code=lang_code,
            daily_data=daily_data
        )
        for lang_code, daily_data in sorted(language_data_map.items())
    ]

    return PracticeDailyResponse(language_data=language_data)

