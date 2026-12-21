"""
User lemma-script statistics endpoints.
"""
import logging
from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.filter import (
    StatsExercisesDailyRequest,
    StatsLeitnerRequest,
    StatsSummaryRequest,
)
from app.schemas.user_lemma_script import (
    DeleteLanguageProgressResponse,
    LanguageActivityResponse,
    LanguagePracticeData,
    LeitnerDistributionResponse,
    PracticeDailyResponse,
    SummaryStatsResponse,
)
from app.services.filter_service.identity import public_stats_filter
from app.services.filter_service.queries import get_visible_language_codes
from app.services.lemma_service.service import validate_language_codes
from app.services.user_lemma_stats_service import (
    CardsMadeStrategy,
    build_language_activity_counts,
    build_leitner_distribution_response,
    build_summary_stats_response,
    merge_time_by_language_and_date,
)
from app.services.user_service import delete_user_lemma_progress_for_language

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/user-lemma-stats", tags=["user-lemma-script-stats"])


@router.get("/language-activity", response_model=LanguageActivityResponse)
def get_language_activity(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Per-language practiced (leitner_bin >= 1) user_lemma_script counts for the current user.

    Used to order learning-language pickers so the user's actively-learning languages
    appear first, sorted by activity descending.
    """
    counts = build_language_activity_counts(session, user_id=current_user.id)
    return LanguageActivityResponse(counts=counts)


@router.delete(
    "/progress/{language_code}",
    response_model=DeleteLanguageProgressResponse,
)
def delete_language_progress(
    language_code: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete the current user's lemma progress for one language.

    Removes ``user_lemma_script`` rows (and exercises that reference them) for
    this authenticated user and ``language_code`` only. Shared lemmas, concepts,
    other languages, and other users' progress are not deleted.
    """
    validate_language_codes(session, [language_code])
    result = delete_user_lemma_progress_for_language(
        session, current_user.id, language_code
    )
    return DeleteLanguageProgressResponse(
        success=True,
        language_code=result["language_code"],
        user_lemma_scripts_deleted=result["user_lemma_scripts_deleted"],
        exercises_deleted=result["exercises_deleted"],
    )


@router.post("/public/{user_id}/summary", response_model=SummaryStatsResponse)
def get_public_user_summary_stats(
    user_id: int,
    request: StatsSummaryRequest,
    session: Session = Depends(get_session),
):
    """Public summary statistics for a specific user (community features).

    Same shape as :func:`get_language_summary_stats`; uses
    :attr:`CardsMadeStrategy.GLOBAL` (one count of concepts created by the
    user, applied to every language row).
    """
    request.filter_config = public_stats_filter(request.filter_config, user_id)
    return build_summary_stats_response(
        session,
        user_id=user_id,
        request=request,
        cards_made=CardsMadeStrategy.GLOBAL,
    )


@router.post("/public/{user_id}/exercises-daily", response_model=PracticeDailyResponse)
def get_public_user_exercises_daily(
    user_id: int,
    request: StatsExercisesDailyRequest,
    session: Session = Depends(get_session)
):
    """
    Get public practice data per language per day for a specific user (for community features).

    Returns minutes spent per language per day (calendar uses time only).
    """
    # Use the provided user_id (no authentication required for public stats)
    request.filter_config = public_stats_filter(request.filter_config, user_id)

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
    language_data_map = merge_time_by_language_and_date(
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
def get_language_summary_stats(
    request: StatsSummaryRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Authenticated summary statistics across all languages.

    Uses :attr:`CardsMadeStrategy.PER_LANGUAGE` (cards made counted per
    language for concepts that have a non-empty lemma_script) and includes
    languages requested via the visible-languages filter even when there is
    no progress data yet.
    """
    return build_summary_stats_response(
        session,
        user_id=current_user.id,
        request=request,
        cards_made=CardsMadeStrategy.PER_LANGUAGE,
    )


@router.post("/leitner-distribution", response_model=LeitnerDistributionResponse)
def get_leitner_distribution(
    request: StatsLeitnerRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Leitner-bin distribution for one language for the current user.

    Bins are inferred dynamically from the data (not hardcoded). Each bin row
    splits into ``count_due`` (``next_review_at <= now``) and ``count_not_due``;
    response also includes ``new_concepts_count`` (lemma_script rows the user
    has not started yet) and the earliest ``next_review_at`` so the client can
    render a "Now" pill when the next review is overdue.
    """
    return build_leitner_distribution_response(
        session, user_id=current_user.id, request=request
    )


@router.post("/exercises-daily", response_model=PracticeDailyResponse)
def get_exercises_daily(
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
    language_data_map = merge_time_by_language_and_date(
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

