"""
User Lemma statistics endpoints.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select, func
from sqlalchemy import and_, cast, Date, or_
from sqlalchemy.sql.expression import case
from sqlalchemy.orm import aliased
from typing import Dict, List
from datetime import date, datetime
import logging
import re
from collections import defaultdict

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Lemma, UserLemma, Exercise, User, Lesson
from app.schemas.user_lemma import (
    SummaryStatsResponse,
    LanguageStat,
    LeitnerDistributionResponse,
    LeitnerBinData,
    PracticeDailyResponse,
    LanguagePracticeData,
    PracticeDailyData
)
from app.schemas.filter import StatsSummaryRequest, StatsLeitnerRequest, StatsExercisesDailyRequest
from app.services.filter_service import (
    build_filtered_query,
    get_visible_language_codes,
)

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/user-lemma-stats", tags=["user-lemma-stats"])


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
    # Join: Concept -> Lemma -> UserLemma -> Exercise
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemma)
    exercise_alias = aliased(Exercise)
    
    stats_query = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label('lemma_count'),
            func.count(func.distinct(exercise_alias.id)).label('exercise_count')
        )
        .select_from(lemma_alias)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id
            )
        )
        .outerjoin(
            exercise_alias,
            exercise_alias.user_lemma_id == user_lemma_alias.id
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            lemma_alias.term.isnot(None),
            lemma_alias.term != ""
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
    total_time_map: Dict[str, int] = {}
    if language_codes_from_results:
        lesson_query = (
            select(
                lesson_alias.learning_language,
                func.count(func.distinct(lesson_alias.id)).label('lesson_count'),
                func.sum(
                    func.extract('epoch', lesson_alias.end_time - lesson_alias.start_time)
                ).label('total_time_seconds')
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
        lesson_counts_map = {row.learning_language: row.lesson_count for row in lesson_results}
        total_time_map = {
            row.learning_language: int(row.total_time_seconds or 0) 
            for row in lesson_results
        }
    
    # Query: Get unique words count per language
    unique_words_map: Dict[str, int] = {}
    if language_codes_from_results:
        words_query = (
            select(
                lemma_alias.language_code,
                lemma_alias.term
            )
            .select_from(lemma_alias)
            .join(
                user_lemma_alias,
                and_(
                    user_lemma_alias.lemma_id == lemma_alias.id,
                    user_lemma_alias.user_id == user_id
                )
            )
            .where(
                lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                lemma_alias.term.isnot(None),
                lemma_alias.term != ""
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
    
    # Build response
    language_stats = [
        LanguageStat(
            language_code=row.language_code,
            lemma_count=row.lemma_count or 0,
            exercise_count=row.exercise_count or 0,
            lesson_count=lesson_counts_map.get(row.language_code, 0),
            total_time_seconds=total_time_map.get(row.language_code, 0),
            unique_words_count=unique_words_map.get(row.language_code, 0)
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
    
    Returns the count of exercises, lessons, or lemmas practiced per language per day,
    or minutes spent per language per day. This endpoint allows viewing other users' statistics.
    
    metric_type: 'exercises' (default), 'lessons', 'lemmas', 'time', or 'words'
    """
    # Use the provided user_id (no authentication required for public stats)
    request.filter_config.user_id = user_id
    
    # Validate metric_type
    if request.metric_type not in ["exercises", "lessons", "lemmas", "time", "words"]:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="metric_type must be 'exercises', 'lessons', 'lemmas', 'time', or 'words'"
        )
    
    # Get visible language codes for later use
    visible_language_codes = get_visible_language_codes(request.filter_config)
    
    language_data_map: Dict[str, List[PracticeDailyData]] = {}
    
    if request.metric_type == "time":
        # Query: Get total time spent per language per day from lessons
        lesson_alias = aliased(Lesson)
        
        if request.cumulative:
            # For cumulative: sum seconds up to each date, then round to minutes (matching summary logic)
            time_query = (
                select(
                    lesson_alias.learning_language.label('language_code'),
                    cast(lesson_alias.end_time, Date).label('practice_date'),
                    func.extract('epoch', lesson_alias.end_time - lesson_alias.start_time).label('duration_seconds')
                )
                .select_from(lesson_alias)
                .where(
                    lesson_alias.user_id == user_id,
                    lesson_alias.end_time.isnot(None),
                    lesson_alias.start_time.isnot(None)
                )
            )
            
            if visible_language_codes:
                time_query = time_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            time_query = time_query.order_by(
                lesson_alias.learning_language,
                cast(lesson_alias.end_time, Date)
            )
            
            results = session.exec(time_query).all()
            
            time_by_lang_date: Dict[str, Dict[date, float]] = defaultdict(lambda: defaultdict(float))
            time_all_dates_by_lang: Dict[str, set] = defaultdict(set)
            
            for row in results:
                lang_code = row.language_code
                practice_date = row.practice_date
                duration_seconds = float(row.duration_seconds or 0)
                
                if isinstance(practice_date, date):
                    practice_date_obj = practice_date
                elif isinstance(practice_date, datetime):
                    practice_date_obj = practice_date.date()
                else:
                    continue
                
                time_by_lang_date[lang_code][practice_date_obj] += duration_seconds
                time_all_dates_by_lang[lang_code].add(practice_date_obj)
            
            for lang_code, dates_set in time_all_dates_by_lang.items():
                sorted_dates = sorted(dates_set)
                cumulative_seconds = 0.0
                
                for practice_date_obj in sorted_dates:
                    cumulative_seconds += time_by_lang_date[lang_code][practice_date_obj]
                    cumulative_minutes = round(int(cumulative_seconds) / 60.0)
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=cumulative_minutes)
                    )
        else:
            time_query = (
                select(
                    lesson_alias.learning_language.label('language_code'),
                    cast(lesson_alias.end_time, Date).label('practice_date'),
                    func.sum(
                        func.extract('epoch', lesson_alias.end_time - lesson_alias.start_time) / 60
                    ).label('count')
                )
                .select_from(lesson_alias)
                .where(
                    lesson_alias.user_id == user_id,
                    lesson_alias.end_time.isnot(None),
                    lesson_alias.start_time.isnot(None)
                )
            )
            
            if visible_language_codes:
                time_query = time_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            time_query = time_query.group_by(
                lesson_alias.learning_language,
                cast(lesson_alias.end_time, Date)
            ).order_by(
                lesson_alias.learning_language,
                cast(lesson_alias.end_time, Date)
            )
            
            results = session.exec(time_query).all()
            
            for row in results:
                lang_code = row.language_code
                practice_date = row.practice_date
                count = int(row.count or 0)
                
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                if lang_code not in language_data_map:
                    language_data_map[lang_code] = []
                
                language_data_map[lang_code].append(
                    PracticeDailyData(date=date_str, count=count)
                )
    
    elif request.metric_type == "lessons":
        lesson_alias = aliased(Lesson)
        
        lessons_query = (
            select(
                lesson_alias.learning_language.label('language_code'),
                cast(lesson_alias.end_time, Date).label('practice_date'),
                func.count(func.distinct(lesson_alias.id)).label('count')
            )
            .select_from(lesson_alias)
            .where(
                lesson_alias.user_id == user_id,
                lesson_alias.end_time.isnot(None)
            )
        )
        
        if visible_language_codes:
            lessons_query = lessons_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        lessons_query = lessons_query.group_by(
            lesson_alias.learning_language,
            cast(lesson_alias.end_time, Date)
        ).order_by(
            lesson_alias.learning_language,
            cast(lesson_alias.end_time, Date)
        )
        
        results = session.exec(lessons_query).all()
        
        lessons_daily_data_by_lang: Dict[str, List[tuple]] = defaultdict(list)
        for row in results:
            lang_code = row.language_code
            practice_date = row.practice_date
            count = row.count
            
            if isinstance(practice_date, date):
                practice_date_obj = practice_date
            elif isinstance(practice_date, datetime):
                practice_date_obj = practice_date.date()
            else:
                continue
            
            lessons_daily_data_by_lang[lang_code].append((practice_date_obj, count))
        
        for lang_code, daily_list in lessons_daily_data_by_lang.items():
            daily_list.sort(key=lambda x: x[0])
            
            if request.cumulative:
                cumulative_sum = 0
                for practice_date_obj, count in daily_list:
                    cumulative_sum += count
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=cumulative_sum)
                    )
            else:
                for practice_date_obj, count in daily_list:
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=count)
                    )
    
    elif request.metric_type == "lemmas":
        concept_query = build_filtered_query(request.filter_config)
        filtered_concept_ids_subquery = concept_query.subquery()
        filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
        
        lemma_alias3 = aliased(Lemma)
        user_lemma_alias3 = aliased(UserLemma)
        exercise_alias3 = aliased(Exercise)
        
        if request.cumulative:
            first_exercise_query = (
                select(
                    user_lemma_alias3.id.label('user_lemma_id'),
                    lemma_alias3.language_code,
                    func.min(cast(exercise_alias3.end_time, Date)).label('first_date')
                )
                .select_from(lemma_alias3)
                .join(
                    user_lemma_alias3,
                    and_(
                        user_lemma_alias3.lemma_id == lemma_alias3.id,
                        user_lemma_alias3.user_id == user_id
                    )
                )
                .join(
                    exercise_alias3,
                    exercise_alias3.user_lemma_id == user_lemma_alias3.id
                )
                .where(
                    lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                    lemma_alias3.term.isnot(None),
                    lemma_alias3.term != "",
                    exercise_alias3.end_time.isnot(None)
                )
            )
            
            if visible_language_codes:
                first_exercise_query = first_exercise_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            first_exercise_query = first_exercise_query.group_by(
                user_lemma_alias3.id,
                lemma_alias3.language_code
            )
            
            first_exercises = session.exec(first_exercise_query).all()
            
            dates_query = (
                select(
                    lemma_alias3.language_code,
                    cast(exercise_alias3.end_time, Date).label('practice_date')
                )
                .select_from(lemma_alias3)
                .join(
                    user_lemma_alias3,
                    and_(
                        user_lemma_alias3.lemma_id == lemma_alias3.id,
                        user_lemma_alias3.user_id == user_id
                    )
                )
                .join(
                    exercise_alias3,
                    exercise_alias3.user_lemma_id == user_lemma_alias3.id
                )
                .where(
                    lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                    lemma_alias3.term.isnot(None),
                    lemma_alias3.term != "",
                    exercise_alias3.end_time.isnot(None)
                )
            )
            
            if visible_language_codes:
                dates_query = dates_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            dates_query = dates_query.distinct().order_by(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date)
            )
            
            all_dates = session.exec(dates_query).all()
            
            first_date_map: Dict[int, date] = {}
            lang_map: Dict[int, str] = {}
            for row in first_exercises:
                first_date_map[row.user_lemma_id] = row.first_date
                lang_map[row.user_lemma_id] = row.language_code
            
            for row in all_dates:
                lang_code = row.language_code
                practice_date = row.practice_date
                
                count = sum(
                    1 for ul_id, first_d in first_date_map.items()
                    if lang_map.get(ul_id) == lang_code and first_d <= practice_date
                )
                
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                if lang_code not in language_data_map:
                    language_data_map[lang_code] = []
                
                language_data_map[lang_code].append(
                    PracticeDailyData(date=date_str, count=count)
                )
        else:
            lemmas_query = (
                select(
                    lemma_alias3.language_code,
                    cast(exercise_alias3.end_time, Date).label('practice_date'),
                    func.count(func.distinct(user_lemma_alias3.id)).label('count')
                )
                .select_from(lemma_alias3)
                .join(
                    user_lemma_alias3,
                    and_(
                        user_lemma_alias3.lemma_id == lemma_alias3.id,
                        user_lemma_alias3.user_id == user_id
                    )
                )
                .join(
                    exercise_alias3,
                    exercise_alias3.user_lemma_id == user_lemma_alias3.id
                )
                .where(
                    lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                    lemma_alias3.term.isnot(None),
                    lemma_alias3.term != "",
                    exercise_alias3.end_time.isnot(None)
                )
            )
            
            if visible_language_codes:
                lemmas_query = lemmas_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            lemmas_query = lemmas_query.group_by(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date)
            ).order_by(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date)
            )
            
            results = session.exec(lemmas_query).all()
            
            for row in results:
                lang_code = row.language_code
                practice_date = row.practice_date
                count = row.count
                
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                if lang_code not in language_data_map:
                    language_data_map[lang_code] = []
                
                language_data_map[lang_code].append(
                    PracticeDailyData(date=date_str, count=count)
                )
    
    elif request.metric_type == "words":
        concept_query = build_filtered_query(request.filter_config)
        filtered_concept_ids_subquery = concept_query.subquery()
        filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
        
        lemma_alias4 = aliased(Lemma)
        user_lemma_alias4 = aliased(UserLemma)
        exercise_alias4 = aliased(Exercise)
        
        base_query = (
            select(
                lemma_alias4.language_code,
                lemma_alias4.term,
                cast(exercise_alias4.end_time, Date).label('practice_date')
            )
            .select_from(lemma_alias4)
            .join(
                user_lemma_alias4,
                and_(
                    user_lemma_alias4.lemma_id == lemma_alias4.id,
                    user_lemma_alias4.user_id == user_id
                )
            )
            .join(
                exercise_alias4,
                exercise_alias4.user_lemma_id == user_lemma_alias4.id
            )
            .where(
                lemma_alias4.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                lemma_alias4.term.isnot(None),
                lemma_alias4.term != "",
                exercise_alias4.end_time.isnot(None)
            )
        )
        
        if visible_language_codes:
            base_query = base_query.where(lemma_alias4.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        base_results = session.exec(base_query).all()
        
        if request.cumulative:
            word_first_date: Dict[str, Dict[str, date]] = defaultdict(dict)
            all_dates_by_lang: Dict[str, set] = defaultdict(set)
            
            for row in base_results:
                lang_code = row.language_code
                term = row.term
                practice_date = row.practice_date
                
                if isinstance(practice_date, date):
                    practice_date_obj = practice_date
                elif isinstance(practice_date, datetime):
                    practice_date_obj = practice_date.date()
                else:
                    continue
                
                all_dates_by_lang[lang_code].add(practice_date_obj)
                
                words = re.split(r"[\s']+", term)
                
                for word in words:
                    word_trimmed = word.strip().lower()
                    if word_trimmed:
                        if word_trimmed not in word_first_date[lang_code]:
                            word_first_date[lang_code][word_trimmed] = practice_date_obj
                        else:
                            if practice_date_obj < word_first_date[lang_code][word_trimmed]:
                                word_first_date[lang_code][word_trimmed] = practice_date_obj
            
            for lang_code, dates_set in all_dates_by_lang.items():
                sorted_dates = sorted(dates_set)
                for practice_date_obj in sorted_dates:
                    count = sum(
                        1 for _, first_d in word_first_date[lang_code].items()
                        if first_d <= practice_date_obj
                    )
                    
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=count)
                    )
        else:
            words_by_lang_date: Dict[str, Dict[str, set]] = defaultdict(lambda: defaultdict(set))
            
            for row in base_results:
                lang_code = row.language_code
                term = row.term
                practice_date = row.practice_date
                
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                words = re.split(r"[\s']+", term)
                
                for word in words:
                    word_trimmed = word.strip().lower()
                    if word_trimmed:
                        words_by_lang_date[lang_code][date_str].add(word_trimmed)
            
            for lang_code, date_words_map in words_by_lang_date.items():
                for date_str, words_set in date_words_map.items():
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=len(words_set))
                    )
    
    else:  # metric_type == "exercises" (default)
        concept_query = build_filtered_query(request.filter_config)
        filtered_concept_ids_subquery = concept_query.subquery()
        filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
        
        lemma_alias3 = aliased(Lemma)
        user_lemma_alias3 = aliased(UserLemma)
        exercise_alias3 = aliased(Exercise)
        
        exercises_query = (
            select(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date).label('practice_date'),
                func.count(exercise_alias3.id).label('count')
            )
            .select_from(lemma_alias3)
            .join(
                user_lemma_alias3,
                and_(
                    user_lemma_alias3.lemma_id == lemma_alias3.id,
                    user_lemma_alias3.user_id == user_id
                )
            )
            .join(
                exercise_alias3,
                exercise_alias3.user_lemma_id == user_lemma_alias3.id
            )
            .where(
                lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                lemma_alias3.term.isnot(None),
                lemma_alias3.term != "",
                exercise_alias3.end_time.isnot(None)
            )
        )
        
        if visible_language_codes:
            exercises_query = exercises_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        exercises_query = exercises_query.group_by(
            lemma_alias3.language_code,
            cast(exercise_alias3.end_time, Date)
        ).order_by(
            lemma_alias3.language_code,
            cast(exercise_alias3.end_time, Date)
        )
        
        results = session.exec(exercises_query).all()
        
        exercises_daily_data_by_lang: Dict[str, List[tuple]] = defaultdict(list)
        for row in results:
            lang_code = row.language_code
            practice_date = row.practice_date
            count = row.count
            
            if isinstance(practice_date, date):
                practice_date_obj = practice_date
            elif isinstance(practice_date, datetime):
                practice_date_obj = practice_date.date()
            else:
                continue
            
            exercises_daily_data_by_lang[lang_code].append((practice_date_obj, count))
        
        for lang_code, daily_list in exercises_daily_data_by_lang.items():
            daily_list.sort(key=lambda x: x[0])
            
            if request.cumulative:
                cumulative_sum = 0
                for practice_date_obj, count in daily_list:
                    cumulative_sum += count
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=cumulative_sum)
                    )
            else:
                for practice_date_obj, count in daily_list:
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=count)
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
    # Join: Concept -> Lemma -> UserLemma -> Exercise
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemma)
    exercise_alias = aliased(Exercise)
    
    stats_query = (
        select(
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label('lemma_count'),
            func.count(func.distinct(exercise_alias.id)).label('exercise_count')
        )
        .select_from(lemma_alias)
        .join(
            user_lemma_alias,
            and_(
                user_lemma_alias.lemma_id == lemma_alias.id,
                user_lemma_alias.user_id == user_id
            )
        )
        .outerjoin(
            exercise_alias,
            exercise_alias.user_lemma_id == user_lemma_alias.id
        )
        .where(
            lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            lemma_alias.term.isnot(None),
            lemma_alias.term != ""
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
    total_time_map: Dict[str, int] = {}
    if language_codes_from_results:
        lesson_query = (
            select(
                lesson_alias.learning_language,
                func.count(func.distinct(lesson_alias.id)).label('lesson_count'),
                func.sum(
                    func.extract('epoch', lesson_alias.end_time - lesson_alias.start_time)
                ).label('total_time_seconds')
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
        lesson_counts_map = {row.learning_language: row.lesson_count for row in lesson_results}
        total_time_map = {
            row.learning_language: int(row.total_time_seconds or 0) 
            for row in lesson_results
        }
    
    # Query: Get unique words count per language
    # Fetch all lemma terms for user and split into words
    unique_words_map: Dict[str, int] = {}
    if language_codes_from_results:
        # Get all lemma terms for the user
        words_query = (
            select(
                lemma_alias.language_code,
                lemma_alias.term
            )
            .select_from(lemma_alias)
            .join(
                user_lemma_alias,
                and_(
                    user_lemma_alias.lemma_id == lemma_alias.id,
                    user_lemma_alias.user_id == user_id
                )
            )
            .where(
                lemma_alias.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                lemma_alias.term.isnot(None),
                lemma_alias.term != ""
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
    
    # Build response
    language_stats = [
        LanguageStat(
            language_code=row.language_code,
            lemma_count=row.lemma_count or 0,
            exercise_count=row.exercise_count or 0,
            lesson_count=lesson_counts_map.get(row.language_code, 0),
            total_time_seconds=total_time_map.get(row.language_code, 0),
            unique_words_count=unique_words_map.get(row.language_code, 0)
        )
        for row in results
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
    
    Returns the distribution of user_lemmas across Leitner bins (dynamically inferred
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
    
    # Query: Get Leitner bin distribution
    # Join: Concept -> Lemma -> UserLemma
    # Use COALESCE to handle any NULL leitner_bin values (treat as 0)
    # Split counts by review status (due vs not due)
    lemma_alias2 = aliased(Lemma)
    user_lemma_alias2 = aliased(UserLemma)
    current_time = datetime.utcnow()
    
    distribution_query = (
        select(
            func.coalesce(user_lemma_alias2.leitner_bin, 0).label('leitner_bin'),
            func.count(user_lemma_alias2.id).label('count'),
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
        .join(
            user_lemma_alias2,
            and_(
                user_lemma_alias2.lemma_id == lemma_alias2.id,
                user_lemma_alias2.user_id == user_id
            )
        )
        .where(
            lemma_alias2.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
            lemma_alias2.language_code == language_code,
            lemma_alias2.term.isnot(None),
            lemma_alias2.term != ""
        )
        .group_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
        .order_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
    )
    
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
    
    return LeitnerDistributionResponse(
        language_code=language_code,
        distribution=distribution
    )


@router.post("/exercises-daily", response_model=PracticeDailyResponse)
async def get_exercises_daily(
    request: StatsExercisesDailyRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Get practice data per language per day.
    
    Returns the count of exercises, lessons, or lemmas practiced per language per day,
    or minutes spent per language per day, filtered by the same criteria as the dictionary/learn features.
    
    metric_type: 'exercises' (default), 'lessons', 'lemmas', 'time', or 'words'
    """
    # Use authenticated user's ID (override any user_id in filter_config for security)
    user_id = current_user.id
    request.filter_config.user_id = user_id
    
    # Validate metric_type
    if request.metric_type not in ["exercises", "lessons", "lemmas", "time", "words"]:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="metric_type must be 'exercises', 'lessons', 'lemmas', 'time', or 'words'"
        )
    
    # Get visible language codes for later use
    visible_language_codes = get_visible_language_codes(request.filter_config)
    
    language_data_map: Dict[str, List[PracticeDailyData]] = {}
    
    if request.metric_type == "time":
        # Query: Get total time spent per language per day from lessons
        lesson_alias = aliased(Lesson)
        
        if request.cumulative:
            # For cumulative: sum seconds up to each date, then round to minutes (matching summary logic)
            # Get all lessons with their dates and durations in seconds
            time_query = (
                select(
                    lesson_alias.learning_language.label('language_code'),
                    cast(lesson_alias.end_time, Date).label('practice_date'),
                    func.extract('epoch', lesson_alias.end_time - lesson_alias.start_time).label('duration_seconds')
                )
                .select_from(lesson_alias)
                .where(
                    lesson_alias.user_id == user_id,
                    lesson_alias.end_time.isnot(None),
                    lesson_alias.start_time.isnot(None)
                )
            )
            
            # Apply visible languages filter if provided
            if visible_language_codes:
                time_query = time_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            time_query = time_query.order_by(
                lesson_alias.learning_language,
                cast(lesson_alias.end_time, Date)
            )
            
            # Execute query
            results = session.exec(time_query).all()
            
            # Group by language and date, then calculate cumulative seconds
            time_by_lang_date: Dict[str, Dict[date, float]] = defaultdict(lambda: defaultdict(float))
            time_all_dates_by_lang: Dict[str, set] = defaultdict(set)
            
            for row in results:
                lang_code = row.language_code
                practice_date = row.practice_date
                duration_seconds = float(row.duration_seconds or 0)
                
                # Convert date
                if isinstance(practice_date, date):
                    practice_date_obj = practice_date
                elif isinstance(practice_date, datetime):
                    practice_date_obj = practice_date.date()
                else:
                    continue
                
                time_by_lang_date[lang_code][practice_date_obj] += duration_seconds
                time_all_dates_by_lang[lang_code].add(practice_date_obj)
            
            # For each language, calculate cumulative seconds up to each date, then round to minutes
            for lang_code, dates_set in time_all_dates_by_lang.items():
                sorted_dates = sorted(dates_set)
                cumulative_seconds = 0.0
                
                for practice_date_obj in sorted_dates:
                    cumulative_seconds += time_by_lang_date[lang_code][practice_date_obj]
                    # Match summary calculation exactly:
                    # Summary: int(total_time_seconds) then (seconds / 60).round()
                    # So we: int(cumulative_seconds) then round(seconds / 60)
                    # Note: round(int(x) / 60) is different from int(x) then round(x/60)
                    # We need to match: round(int(cumulative_seconds) / 60.0)
                    cumulative_minutes = round(int(cumulative_seconds) / 60.0)
                    
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=cumulative_minutes)
                    )
        else:
            # Non-cumulative: get minutes per day (round per day)
            time_query = (
                select(
                    lesson_alias.learning_language.label('language_code'),
                    cast(lesson_alias.end_time, Date).label('practice_date'),
                    func.sum(
                        func.extract('epoch', lesson_alias.end_time - lesson_alias.start_time) / 60
                    ).label('count')  # Convert seconds to minutes
                )
                .select_from(lesson_alias)
                .where(
                    lesson_alias.user_id == user_id,
                    lesson_alias.end_time.isnot(None),
                    lesson_alias.start_time.isnot(None)
                )
            )
            
            # Apply visible languages filter if provided
            if visible_language_codes:
                time_query = time_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            time_query = time_query.group_by(
                lesson_alias.learning_language,
                cast(lesson_alias.end_time, Date)
            ).order_by(
                lesson_alias.learning_language,
                cast(lesson_alias.end_time, Date)
            )
            
            # Execute query
            results = session.exec(time_query).all()
            
            # Group results by language_code
            for row in results:
                lang_code = row.language_code
                practice_date = row.practice_date
                count = int(row.count or 0)  # Round to integer minutes
                
                # Convert date to ISO format string
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                if lang_code not in language_data_map:
                    language_data_map[lang_code] = []
                
                language_data_map[lang_code].append(
                    PracticeDailyData(date=date_str, count=count)
                )
    
    elif request.metric_type == "lessons":
        # Query: Get lessons per language per day
        lesson_alias = aliased(Lesson)
        
        lessons_query = (
            select(
                lesson_alias.learning_language.label('language_code'),
                cast(lesson_alias.end_time, Date).label('practice_date'),
                func.count(func.distinct(lesson_alias.id)).label('count')
            )
            .select_from(lesson_alias)
            .where(
                lesson_alias.user_id == user_id,
                lesson_alias.end_time.isnot(None)
            )
        )
        
        # Apply visible languages filter if provided
        if visible_language_codes:
            lessons_query = lessons_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        lessons_query = lessons_query.group_by(
            lesson_alias.learning_language,
            cast(lesson_alias.end_time, Date)
        ).order_by(
            lesson_alias.learning_language,
            cast(lesson_alias.end_time, Date)
        )
        
        # Execute query
        results = session.exec(lessons_query).all()
        
        # Group results by language_code
        lessons_daily_data_by_lang: Dict[str, List[tuple]] = defaultdict(list)
        for row in results:
            lang_code = row.language_code
            practice_date = row.practice_date
            count = row.count
            
            # Convert date
            if isinstance(practice_date, date):
                practice_date_obj = practice_date
            elif isinstance(practice_date, datetime):
                practice_date_obj = practice_date.date()
            else:
                continue
            
            lessons_daily_data_by_lang[lang_code].append((practice_date_obj, count))
        
        # Process cumulative if needed
        for lang_code, daily_list in lessons_daily_data_by_lang.items():
            # Sort by date
            daily_list.sort(key=lambda x: x[0])
            
            if request.cumulative:
                # Calculate running sum
                cumulative_sum = 0
                for practice_date_obj, count in daily_list:
                    cumulative_sum += count
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=cumulative_sum)
                    )
            else:
                # Non-cumulative: use daily values as-is
                for practice_date_obj, count in daily_list:
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=count)
                    )
    
    elif request.metric_type == "lemmas":
        # Query: Get distinct lemmas practiced per language per day
        # Join: Concept -> Lemma -> UserLemma -> Exercise
        concept_query = build_filtered_query(request.filter_config)
        
        # Get filtered concept IDs
        filtered_concept_ids_subquery = concept_query.subquery()
        filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
        
        lemma_alias3 = aliased(Lemma)
        user_lemma_alias3 = aliased(UserLemma)
        exercise_alias3 = aliased(Exercise)
        
        if request.cumulative:
            # For cumulative: find first exercise date for each user_lemma, then count up to each date
            # First, get the first exercise date for each user_lemma
            first_exercise_query = (
                select(
                    user_lemma_alias3.id.label('user_lemma_id'),
                    lemma_alias3.language_code,
                    func.min(cast(exercise_alias3.end_time, Date)).label('first_date')
                )
                .select_from(lemma_alias3)
                .join(
                    user_lemma_alias3,
                    and_(
                        user_lemma_alias3.lemma_id == lemma_alias3.id,
                        user_lemma_alias3.user_id == user_id
                    )
                )
                .join(
                    exercise_alias3,
                    exercise_alias3.user_lemma_id == user_lemma_alias3.id
                )
                .where(
                    lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                    lemma_alias3.term.isnot(None),
                    lemma_alias3.term != "",
                    exercise_alias3.end_time.isnot(None)
                )
            )
            
            if visible_language_codes:
                first_exercise_query = first_exercise_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            first_exercise_query = first_exercise_query.group_by(
                user_lemma_alias3.id,
                lemma_alias3.language_code
            )
            
            first_exercises = session.exec(first_exercise_query).all()
            
            # Get all unique dates from exercises
            dates_query = (
                select(
                    lemma_alias3.language_code,
                    cast(exercise_alias3.end_time, Date).label('practice_date')
                )
                .select_from(lemma_alias3)
                .join(
                    user_lemma_alias3,
                    and_(
                        user_lemma_alias3.lemma_id == lemma_alias3.id,
                        user_lemma_alias3.user_id == user_id
                    )
                )
                .join(
                    exercise_alias3,
                    exercise_alias3.user_lemma_id == user_lemma_alias3.id
                )
                .where(
                    lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                    lemma_alias3.term.isnot(None),
                    lemma_alias3.term != "",
                    exercise_alias3.end_time.isnot(None)
                )
            )
            
            if visible_language_codes:
                dates_query = dates_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            dates_query = dates_query.distinct().order_by(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date)
            )
            
            all_dates = session.exec(dates_query).all()
            
            # Build map of first exercise date per user_lemma
            first_date_map: Dict[int, date] = {}
            lang_map: Dict[int, str] = {}
            for row in first_exercises:
                first_date_map[row.user_lemma_id] = row.first_date
                lang_map[row.user_lemma_id] = row.language_code
            
            # For each date, count distinct user_lemmas where first_date <= current_date
            for row in all_dates:
                lang_code = row.language_code
                practice_date = row.practice_date
                
                # Count user_lemmas for this language where first_date <= practice_date
                count = sum(
                    1 for ul_id, first_d in first_date_map.items()
                    if lang_map.get(ul_id) == lang_code and first_d <= practice_date
                )
                
                # Convert date to ISO format string
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                if lang_code not in language_data_map:
                    language_data_map[lang_code] = []
                
                language_data_map[lang_code].append(
                    PracticeDailyData(date=date_str, count=count)
                )
        else:
            # Non-cumulative: count distinct user_lemma_id per day
            lemmas_query = (
                select(
                    lemma_alias3.language_code,
                    cast(exercise_alias3.end_time, Date).label('practice_date'),
                    func.count(func.distinct(user_lemma_alias3.id)).label('count')
                )
                .select_from(lemma_alias3)
                .join(
                    user_lemma_alias3,
                    and_(
                        user_lemma_alias3.lemma_id == lemma_alias3.id,
                        user_lemma_alias3.user_id == user_id
                    )
                )
                .join(
                    exercise_alias3,
                    exercise_alias3.user_lemma_id == user_lemma_alias3.id
                )
                .where(
                    lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                    lemma_alias3.term.isnot(None),
                    lemma_alias3.term != "",
                    exercise_alias3.end_time.isnot(None)
                )
            )
            
            # Apply visible languages filter if provided
            if visible_language_codes:
                lemmas_query = lemmas_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
            
            lemmas_query = lemmas_query.group_by(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date)
            ).order_by(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date)
            )
            
            # Execute query
            results = session.exec(lemmas_query).all()
            
            # Group results by language_code
            for row in results:
                lang_code = row.language_code
                practice_date = row.practice_date
                count = row.count
                
                # Convert date to ISO format string
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                if lang_code not in language_data_map:
                    language_data_map[lang_code] = []
                
                language_data_map[lang_code].append(
                    PracticeDailyData(date=date_str, count=count)
                )
    
    elif request.metric_type == "words":
        # Query: Get distinct words from lemma terms practiced per language per day
        # Split lemma.term by spaces and apostrophes, count distinct words per day
        # Join: Concept -> Lemma -> UserLemma -> Exercise
        concept_query = build_filtered_query(request.filter_config)
        
        # Get filtered concept IDs
        filtered_concept_ids_subquery = concept_query.subquery()
        filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
        
        lemma_alias4 = aliased(Lemma)
        user_lemma_alias4 = aliased(UserLemma)
        exercise_alias4 = aliased(Exercise)
        
        # Build base query to get lemmas with exercises
        base_query = (
            select(
                lemma_alias4.language_code,
                lemma_alias4.term,
                cast(exercise_alias4.end_time, Date).label('practice_date')
            )
            .select_from(lemma_alias4)
            .join(
                user_lemma_alias4,
                and_(
                    user_lemma_alias4.lemma_id == lemma_alias4.id,
                    user_lemma_alias4.user_id == user_id
                )
            )
            .join(
                exercise_alias4,
                exercise_alias4.user_lemma_id == user_lemma_alias4.id
            )
            .where(
                lemma_alias4.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                lemma_alias4.term.isnot(None),
                lemma_alias4.term != "",
                exercise_alias4.end_time.isnot(None)
            )
        )
        
        # Apply visible languages filter if provided
        if visible_language_codes:
            base_query = base_query.where(lemma_alias4.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        # Execute base query to get all lemma terms with dates
        base_results = session.exec(base_query).all()
        
        if request.cumulative:
            # For cumulative: find first exercise date for each unique word, then count up to each date
            # Process all words and track their first encounter date
            word_first_date: Dict[str, Dict[str, date]] = defaultdict(dict)  # lang_code -> word -> first_date
            all_dates_by_lang: Dict[str, set] = defaultdict(set)
            
            for row in base_results:
                lang_code = row.language_code
                term = row.term
                practice_date = row.practice_date
                
                # Convert date
                if isinstance(practice_date, date):
                    practice_date_obj = practice_date
                elif isinstance(practice_date, datetime):
                    practice_date_obj = practice_date.date()
                else:
                    continue
                
                all_dates_by_lang[lang_code].add(practice_date_obj)
                
                # Split term by spaces and apostrophes
                words = re.split(r"[\s']+", term)
                
                # Track first encounter date for each word
                for word in words:
                    word_trimmed = word.strip().lower()
                    if word_trimmed:
                        if word_trimmed not in word_first_date[lang_code]:
                            word_first_date[lang_code][word_trimmed] = practice_date_obj
                        else:
                            # Update if this is an earlier date
                            if practice_date_obj < word_first_date[lang_code][word_trimmed]:
                                word_first_date[lang_code][word_trimmed] = practice_date_obj
            
            # For each date, count distinct words where first_date <= current_date
            for lang_code, dates_set in all_dates_by_lang.items():
                sorted_dates = sorted(dates_set)
                for practice_date_obj in sorted_dates:
                    # Count words for this language where first_date <= practice_date_obj
                    count = sum(
                        1 for _, first_d in word_first_date[lang_code].items()
                        if first_d <= practice_date_obj
                    )
                    
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=count)
                    )
        else:
            # Non-cumulative: count distinct words per day per language
            words_by_lang_date: Dict[str, Dict[str, set]] = defaultdict(lambda: defaultdict(set))
            
            for row in base_results:
                lang_code = row.language_code
                term = row.term
                practice_date = row.practice_date
                
                # Convert date to ISO format string
                if isinstance(practice_date, date):
                    date_str = practice_date.isoformat()
                elif isinstance(practice_date, datetime):
                    date_str = practice_date.date().isoformat()
                else:
                    date_str = str(practice_date)
                
                # Split term by spaces and apostrophes
                # Use regex to split on one or more spaces or apostrophes
                words = re.split(r"[\s']+", term)
                
                # Add non-empty words (lowercased) to the set for this language/date
                for word in words:
                    word_trimmed = word.strip().lower()
                    if word_trimmed:
                        words_by_lang_date[lang_code][date_str].add(word_trimmed)
            
            # Build response data
            for lang_code, date_words_map in words_by_lang_date.items():
                for date_str, words_set in date_words_map.items():
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=len(words_set))
                    )
    
    else:  # metric_type == "exercises" (default)
        # Query: Get exercises per language per day
        # Join: Concept -> Lemma -> UserLemma -> Exercise
        # Group by language_code and date (cast end_time to date)
        concept_query = build_filtered_query(request.filter_config)
        
        # Get filtered concept IDs
        filtered_concept_ids_subquery = concept_query.subquery()
        filtered_concept_ids = select(filtered_concept_ids_subquery.c.id)
        
        lemma_alias3 = aliased(Lemma)
        user_lemma_alias3 = aliased(UserLemma)
        exercise_alias3 = aliased(Exercise)
        
        exercises_query = (
            select(
                lemma_alias3.language_code,
                cast(exercise_alias3.end_time, Date).label('practice_date'),
                func.count(exercise_alias3.id).label('count')
            )
            .select_from(lemma_alias3)
            .join(
                user_lemma_alias3,
                and_(
                    user_lemma_alias3.lemma_id == lemma_alias3.id,
                    user_lemma_alias3.user_id == user_id
                )
            )
            .join(
                exercise_alias3,
                exercise_alias3.user_lemma_id == user_lemma_alias3.id
            )
            .where(
                lemma_alias3.concept_id.in_(filtered_concept_ids),  # type: ignore[attr-defined]
                lemma_alias3.term.isnot(None),
                lemma_alias3.term != "",
                exercise_alias3.end_time.isnot(None)
            )
        )
        
        # Apply visible languages filter if provided
        if visible_language_codes:
            exercises_query = exercises_query.where(lemma_alias3.language_code.in_(visible_language_codes))  # type: ignore[attr-defined]
        
        exercises_query = exercises_query.group_by(
            lemma_alias3.language_code,
            cast(exercise_alias3.end_time, Date)
        ).order_by(
            lemma_alias3.language_code,
            cast(exercise_alias3.end_time, Date)
        )
        
        # Execute query
        results = session.exec(exercises_query).all()
        
        # Group results by language_code
        exercises_daily_data_by_lang: Dict[str, List[tuple]] = defaultdict(list)
        for row in results:
            lang_code = row.language_code
            practice_date = row.practice_date
            count = row.count
            
            # Convert date
            if isinstance(practice_date, date):
                practice_date_obj = practice_date
            elif isinstance(practice_date, datetime):
                practice_date_obj = practice_date.date()
            else:
                continue
            
            exercises_daily_data_by_lang[lang_code].append((practice_date_obj, count))
        
        # Process cumulative if needed
        for lang_code, daily_list in exercises_daily_data_by_lang.items():
            # Sort by date
            daily_list.sort(key=lambda x: x[0])
            
            if request.cumulative:
                # Calculate running sum
                cumulative_sum = 0
                for practice_date_obj, count in daily_list:
                    cumulative_sum += count
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=cumulative_sum)
                    )
            else:
                # Non-cumulative: use daily values as-is
                for practice_date_obj, count in daily_list:
                    date_str = practice_date_obj.isoformat()
                    
                    if lang_code not in language_data_map:
                        language_data_map[lang_code] = []
                    
                    language_data_map[lang_code].append(
                        PracticeDailyData(date=date_str, count=count)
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

