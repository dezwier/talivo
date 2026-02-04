"""
Users endpoint for community features.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, Query
from sqlmodel import Session
from typing import Optional

from app.core.database import get_session
from app.models.models import User
from app.schemas.auth import UserResponse
from app.schemas.leaderboard import LeaderboardEntry, LeaderboardResponse, TimeFrame, UsersResponse
from app.services.user_service import (
    get_all_users,
    get_all_users_sorted_by_username,
    get_users_by_ids,
    get_user_stats_data,
    process_user_stats,
    get_cards_made_leaderboard_data,
    get_cards_learned_leaderboard_data,
    get_words_learned_leaderboard_data,
    process_words_learned_data,
    get_time_spent_leaderboard_data,
    get_graduated_leaderboard_data,
    get_time_frame_start,
)


router = APIRouter(prefix="/users", tags=["users"])


@router.get("", response_model=UsersResponse)
async def get_all_users(
    session: Session = Depends(get_session)
):
    """
    Get all users with their statistics, sorted by total words learned (descending).
    
    Returns users with:
    - User information
    - Top language (language with most words)
    - Lemma and word counts for top language
    - Total words learned across all languages
    """
    # Get all users
    users = get_all_users(session)
    
    # Get all stats for all users
    stats_results, words_results = get_user_stats_data(session)
    
    # Process stats and build responses
    users_with_stats = process_user_stats(users, stats_results, words_results)
    
    return UsersResponse(users=users_with_stats)


@router.get("/list", response_model=LeaderboardResponse)
async def get_all_users_list(
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    session: Session = Depends(get_session)
):
    """
    Get a paginated list of all users, sorted by username.
    
    Returns all users with pagination support.
    """
    # Get all users, sorted by username
    all_users = get_all_users_sorted_by_username(session)
    
    # Calculate pagination
    total = len(all_users)
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    
    # Apply pagination
    start_idx = (page - 1) * page_size
    end_idx = start_idx + page_size
    paginated_users = all_users[start_idx:end_idx]
    
    # Create leaderboard entries (using rank as index)
    leaderboard_entries = []
    for idx, user in enumerate(paginated_users, start=start_idx + 1):
        user_response = UserResponse(
            id=user.id,
            username=user.username,
            email=user.email,
            lang_native=user.lang_native,
            lang_learning=user.lang_learning,
            created_at=user.created_at.isoformat(),
            full_name=user.full_name,
            image_url=user.image_url,
            leitner_interval_start=user.leitner_interval_start,
            daily_goal=user.daily_goal,
        )
        leaderboard_entries.append(
            LeaderboardEntry(
                user=user_response,
                count=0,  # No count for simple user list
                rank=idx
            )
        )
    
    return LeaderboardResponse(
        entries=leaderboard_entries,
        total=total,
        page=page,
        page_size=page_size,
        total_pages=total_pages
    )


@router.get("/leaderboard/cards-made", response_model=LeaderboardResponse)
async def get_cards_made_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.ALL_TIME, description="Time frame filter"),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    session: Session = Depends(get_session)
):
    """
    Get leaderboard of users sorted by number of concepts (cards) created.
    
    Returns users sorted by number of concepts created within the specified time frame.
    If language_codes is provided, only counts concepts that have at least one lemma in those languages.
    """
    # Get time frame start date
    time_frame_start = get_time_frame_start(time_frame)
    
    # Parse language codes if provided
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(',') if lang.strip()]
        if lang_list:
            language_filter = lang_list
    
    # Get leaderboard data
    results = get_cards_made_leaderboard_data(session, time_frame_start, language_filter)
    
    # Create a map of user_id -> count
    user_counts = {user_id: count for user_id, count in results}
    
    # Get all users that have created concepts
    user_ids = list(user_counts.keys())
    if not user_ids:
        return LeaderboardResponse(
            entries=[],
            total=0,
            page=page,
            page_size=page_size,
            total_pages=0
        )
    
    # Get user objects
    users = get_users_by_ids(session, user_ids)
    
    # Create leaderboard entries
    entries = []
    for user in users:
        count = user_counts.get(user.id, 0)
        if count > 0:
            user_response = UserResponse(
                id=user.id,
                username=user.username,
                email=user.email,
                lang_native=user.lang_native,
                lang_learning=user.lang_learning,
                created_at=user.created_at.isoformat(),
                full_name=user.full_name,
                image_url=user.image_url,
                leitner_interval_start=user.leitner_interval_start,
                daily_goal=user.daily_goal,
            )
            entries.append({
                'user': user_response,
                'count': count
            })
    
    # Sort by count descending
    entries.sort(key=lambda x: x['count'], reverse=True)
    
    # Calculate pagination
    total = len(entries)
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    
    # Apply pagination
    start_idx = (page - 1) * page_size
    end_idx = start_idx + page_size
    paginated_entries = entries[start_idx:end_idx]
    
    # Add rank to entries
    leaderboard_entries = []
    for idx, entry in enumerate(paginated_entries, start=start_idx + 1):
        leaderboard_entries.append(
            LeaderboardEntry(
                user=entry['user'],
                count=entry['count'],
                rank=idx
            )
        )
    
    return LeaderboardResponse(
        entries=leaderboard_entries,
        total=total,
        page=page,
        page_size=page_size,
        total_pages=total_pages
    )


@router.get("/leaderboard/words-learned", response_model=LeaderboardResponse)
async def get_words_learned_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.ALL_TIME, description="Time frame filter"),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    session: Session = Depends(get_session)
):
    """
    Get leaderboard of users sorted by number of unique words learned.
    
    Returns users sorted by number of unique words (split from lemma terms) learned within the specified time frame.
    If language_codes is provided, only counts words from lemmas in those languages.
    """
    # Get time frame start date
    time_frame_start = get_time_frame_start(time_frame)
    
    # Parse language codes if provided
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(',') if lang.strip()]
        if lang_list:
            language_filter = lang_list
    
    # Get words learned data
    words_data = get_words_learned_leaderboard_data(session, time_frame_start, language_filter)
    
    # Process words and count unique words per user
    user_counts = process_words_learned_data(words_data)
    
    # Get all users that have learned words
    user_ids = list(user_counts.keys())
    if not user_ids:
        return LeaderboardResponse(
            entries=[],
            total=0,
            page=page,
            page_size=page_size,
            total_pages=0
        )
    
    # Get user objects
    users = get_users_by_ids(session, user_ids)
    
    # Create leaderboard entries
    entries = []
    for user in users:
        count = user_counts.get(user.id, 0)
        if count > 0:
            user_response = UserResponse(
                id=user.id,
                username=user.username,
                email=user.email,
                lang_native=user.lang_native,
                lang_learning=user.lang_learning,
                created_at=user.created_at.isoformat(),
                full_name=user.full_name,
                image_url=user.image_url,
                leitner_interval_start=user.leitner_interval_start,
                daily_goal=user.daily_goal,
            )
            entries.append({
                'user': user_response,
                'count': count
            })
    
    # Sort by count descending
    entries.sort(key=lambda x: x['count'], reverse=True)
    
    # Calculate pagination
    total = len(entries)
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    
    # Apply pagination
    start_idx = (page - 1) * page_size
    end_idx = start_idx + page_size
    paginated_entries = entries[start_idx:end_idx]
    
    # Add rank to entries
    leaderboard_entries = []
    for idx, entry in enumerate(paginated_entries, start=start_idx + 1):
        leaderboard_entries.append(
            LeaderboardEntry(
                user=entry['user'],
                count=entry['count'],
                rank=idx
            )
        )
    
    return LeaderboardResponse(
        entries=leaderboard_entries,
        total=total,
        page=page,
        page_size=page_size,
        total_pages=total_pages
    )


def _build_leaderboard_response(
    session: Session,
    results: list,
    page: int,
    page_size: int,
) -> LeaderboardResponse:
    """Build LeaderboardResponse from (user_id, count) or (user_id, total_seconds) results."""
    user_counts = {user_id: count for user_id, count in results}
    user_ids = list(user_counts.keys())
    if not user_ids:
        return LeaderboardResponse(
            entries=[],
            total=0,
            page=page,
            page_size=page_size,
            total_pages=0,
        )
    users = get_users_by_ids(session, user_ids)
    entries = []
    for user in users:
        count = user_counts.get(user.id, 0)
        if count > 0:
            user_response = UserResponse(
                id=user.id,
                username=user.username,
                email=user.email,
                lang_native=user.lang_native,
                lang_learning=user.lang_learning,
                created_at=user.created_at.isoformat(),
                full_name=user.full_name,
                image_url=user.image_url,
            leitner_interval_start=user.leitner_interval_start,
            daily_goal=user.daily_goal,
        )
            entries.append({"user": user_response, "count": count})
    entries.sort(key=lambda x: x["count"], reverse=True)
    total = len(entries)
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    start_idx = (page - 1) * page_size
    end_idx = start_idx + page_size
    paginated_entries = entries[start_idx:end_idx]
    leaderboard_entries = [
        LeaderboardEntry(user=e["user"], count=e["count"], rank=start_idx + i + 1)
        for i, e in enumerate(paginated_entries)
    ]
    return LeaderboardResponse(
        entries=leaderboard_entries,
        total=total,
        page=page,
        page_size=page_size,
        total_pages=total_pages,
    )


@router.get("/leaderboard/cards-learned", response_model=LeaderboardResponse)
async def get_cards_learned_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.ALL_TIME, description="Time frame filter"),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    session: Session = Depends(get_session),
):
    """
    Get leaderboard of users sorted by number of cards learned (exercises completed), all languages summed.
    """
    time_frame_start = get_time_frame_start(time_frame)
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(",") if lang.strip()]
        if lang_list:
            language_filter = lang_list
    results = get_cards_learned_leaderboard_data(session, time_frame_start, language_filter)
    return _build_leaderboard_response(session, results, page, page_size)


@router.get("/leaderboard/time-spent", response_model=LeaderboardResponse)
async def get_time_spent_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.ALL_TIME, description="Time frame filter"),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    session: Session = Depends(get_session),
):
    """
    Get leaderboard of users sorted by total time spent (lesson duration in seconds), all languages summed.
    """
    time_frame_start = get_time_frame_start(time_frame)
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(",") if lang.strip()]
        if lang_list:
            language_filter = lang_list
    results = get_time_spent_leaderboard_data(session, time_frame_start, language_filter)
    return _build_leaderboard_response(session, results, page, page_size)


@router.get("/leaderboard/graduated", response_model=LeaderboardResponse)
async def get_graduated_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.ALL_TIME, description="Time frame filter"),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    session: Session = Depends(get_session),
):
    """
    Get leaderboard of users sorted by number of cards graduated (leitner_bin >= 10).
    """
    time_frame_start = get_time_frame_start(time_frame)
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(",") if lang.strip()]
        if lang_list:
            language_filter = lang_list
    results = get_graduated_leaderboard_data(session, time_frame_start, language_filter)
    return _build_leaderboard_response(session, results, page, page_size)

