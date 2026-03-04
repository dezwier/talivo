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
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.auth import UserResponse
from app.schemas.leaderboard import LeaderboardEntry, LeaderboardResponse, TimeFrame, UsersResponse
from app.schemas.trophy import TrophyResponse, TrophiesResponse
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
    get_graduated_leaderboard_data,
    get_time_frame_range,
    get_trophies_for_user,
)
from app.services.subscription_service import get_subscriber_user_ids


router = APIRouter(prefix="/users", tags=["users"])


@router.get("/me/trophies", response_model=TrophiesResponse)
async def get_my_trophies(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get trophies for the authenticated user."""
    trophies = get_trophies_for_user(session, current_user.id)
    return TrophiesResponse(
        trophies=[
            TrophyResponse(
                id=t.id,
                category=t.category,
                period_type=t.period_type,
                period_start=t.period_start.date().isoformat(),
                language_code=t.language_code,
                rank=t.rank,
            )
            for t in trophies
        ]
    )


@router.get("/{user_id:int}/trophies", response_model=TrophiesResponse)
async def get_user_trophies(
    user_id: int,
    session: Session = Depends(get_session),
):
    """Get trophies for a user (public, for profile drawer)."""
    trophies = get_trophies_for_user(session, user_id)
    return TrophiesResponse(
        trophies=[
            TrophyResponse(
                id=t.id,
                category=t.category,
                period_type=t.period_type,
                period_start=t.period_start.date().isoformat(),
                language_code=t.language_code,
                rank=t.rank,
            )
            for t in trophies
        ]
    )


@router.get("", response_model=UsersResponse)
async def get_users(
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
    users_with_stats = process_user_stats(session, users, stats_results, words_results)
    
    return UsersResponse(users=users_with_stats)


@router.get("/list", response_model=LeaderboardResponse)
async def get_all_users_list(
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: Optional[int] = Query(None, ge=0, description="Skip this many items (used with limit)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items (used with offset for show-more)"),
    session: Session = Depends(get_session),
):
    """
    Get a paginated list of all users, sorted by username.
    
    Returns all users with pagination support.
    When offset and limit are provided, they override page/page_size for slicing.
    """
    # Get all users, sorted by username
    all_users = get_all_users_sorted_by_username(session)
    total = len(all_users)
    if offset is not None and limit is not None:
        start_idx = offset
        end_idx = min(offset + limit, total)
        page_size = limit
        page = (offset // limit) + 1 if limit else 1
    else:
        start_idx = (page - 1) * page_size
        end_idx = start_idx + page_size
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    paginated_users = all_users[start_idx:end_idx]
    subscriber_ids = get_subscriber_user_ids(session, [u.id for u in paginated_users])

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
            is_subscriber=user.id in subscriber_ids,
            is_admin=user.is_admin,
            timezone=user.timezone,
            trophy_write_count=getattr(user, "trophy_write_count", 0),
            trophy_learn_count=getattr(user, "trophy_learn_count", 0),
            trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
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
    time_frame: TimeFrame = Query(TimeFrame.YEAR, description="Time frame filter"),
    period_offset: int = Query(0, description="0=current period, -1=previous, -2=two ago, etc."),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: Optional[int] = Query(None, ge=0, description="Skip this many items (used with limit)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items (used with offset)"),
    session: Session = Depends(get_session),
):
    """
    Get leaderboard of users sorted by number of concepts (cards) created.
    
    Returns users sorted by number of concepts created within the specified time frame.
    If language_codes is provided, only counts concepts that have at least one lemma in those languages.
    """
    time_frame_start, time_frame_end = get_time_frame_range(time_frame, period_offset)
    if time_frame_start is None:
        return LeaderboardResponse(entries=[], total=0, page=page, page_size=page_size, total_pages=0)
    
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(',') if lang.strip()]
        if lang_list:
            language_filter = lang_list
    
    results = get_cards_made_leaderboard_data(
        session, time_frame_start, language_filter, time_frame_end=time_frame_end
    )
    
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
    subscriber_ids = get_subscriber_user_ids(session, user_ids)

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
                is_subscriber=user.id in subscriber_ids,
                is_admin=user.is_admin,
                timezone=user.timezone,
                trophy_write_count=getattr(user, "trophy_write_count", 0),
                trophy_learn_count=getattr(user, "trophy_learn_count", 0),
                trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
            )
            entries.append({
                'user': user_response,
                'count': count
            })

    # Sort by count descending
    entries.sort(key=lambda x: x['count'], reverse=True)
    total = len(entries)
    if offset is not None and limit is not None:
        start_idx = offset
        end_idx = min(offset + limit, total)
        page_size = limit
        page = (offset // limit) + 1 if limit else 1
    else:
        start_idx = (page - 1) * page_size
        end_idx = start_idx + page_size
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    paginated_entries = entries[start_idx:end_idx]
    leaderboard_entries = [
        LeaderboardEntry(user=e['user'], count=e['count'], rank=start_idx + i + 1)
        for i, e in enumerate(paginated_entries)
    ]
    return LeaderboardResponse(
        entries=leaderboard_entries,
        total=total,
        page=page,
        page_size=page_size,
        total_pages=total_pages
    )


@router.get("/leaderboard/words-learned", response_model=LeaderboardResponse)
async def get_words_learned_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.YEAR, description="Time frame filter"),
    period_offset: int = Query(0, description="0=current period, -1=previous, -2=two ago, etc."),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: Optional[int] = Query(None, ge=0, description="Skip this many items (used with limit)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items (used with offset)"),
    session: Session = Depends(get_session),
):
    """
    Get leaderboard of users sorted by number of unique words learned.
    
    Returns users sorted by number of unique words (split from lemma terms) learned within the specified time frame.
    If language_codes is provided, only counts words from lemmas in those languages.
    """
    time_frame_start, time_frame_end = get_time_frame_range(time_frame, period_offset)
    if time_frame_start is None:
        return LeaderboardResponse(entries=[], total=0, page=page, page_size=page_size, total_pages=0)
    
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(',') if lang.strip()]
        if lang_list:
            language_filter = lang_list
    
    words_data = get_words_learned_leaderboard_data(
        session, time_frame_start, language_filter, time_frame_end=time_frame_end
    )
    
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
    subscriber_ids = get_subscriber_user_ids(session, user_ids)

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
                is_subscriber=user.id in subscriber_ids,
                is_admin=user.is_admin,
                timezone=user.timezone,
                trophy_write_count=getattr(user, "trophy_write_count", 0),
                trophy_learn_count=getattr(user, "trophy_learn_count", 0),
                trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
            )
            entries.append({
                'user': user_response,
                'count': count
            })

    # Sort by count descending
    entries.sort(key=lambda x: x['count'], reverse=True)
    total = len(entries)
    if offset is not None and limit is not None:
        start_idx = offset
        end_idx = min(offset + limit, total)
        page_size = limit
        page = (offset // limit) + 1 if limit else 1
    else:
        start_idx = (page - 1) * page_size
        end_idx = start_idx + page_size
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    paginated_entries = entries[start_idx:end_idx]
    leaderboard_entries = [
        LeaderboardEntry(user=e['user'], count=e['count'], rank=start_idx + i + 1)
        for i, e in enumerate(paginated_entries)
    ]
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
    offset: Optional[int] = None,
    limit: Optional[int] = None,
) -> LeaderboardResponse:
    """Build LeaderboardResponse from (user_id, count) or (user_id, total_seconds) results.
    When offset and limit are provided, they override page/page_size for slicing."""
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
    subscriber_ids = get_subscriber_user_ids(session, user_ids)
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
                is_subscriber=user.id in subscriber_ids,
                is_admin=user.is_admin,
                timezone=user.timezone,
                trophy_write_count=getattr(user, "trophy_write_count", 0),
                trophy_learn_count=getattr(user, "trophy_learn_count", 0),
                trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
            )
            entries.append({"user": user_response, "count": count})
    entries.sort(key=lambda x: x["count"], reverse=True)
    total = len(entries)
    if offset is not None and limit is not None:
        start_idx = offset
        end_idx = min(offset + limit, total)
        page_size = limit
        page = (offset // limit) + 1 if limit else 1
    else:
        start_idx = (page - 1) * page_size
        end_idx = start_idx + page_size
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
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
    time_frame: TimeFrame = Query(TimeFrame.YEAR, description="Time frame filter"),
    period_offset: int = Query(0, description="0=current period, -1=previous, -2=two ago, etc."),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: Optional[int] = Query(None, ge=0, description="Skip this many items (used with limit)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items (used with offset)"),
    session: Session = Depends(get_session),
):
    """
    Get leaderboard of users sorted by number of cards learned (exercises completed), all languages summed.
    """
    time_frame_start, time_frame_end = get_time_frame_range(time_frame, period_offset)
    if time_frame_start is None:
        return LeaderboardResponse(entries=[], total=0, page=page, page_size=page_size, total_pages=0)
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(",") if lang.strip()]
        if lang_list:
            language_filter = lang_list
    results = get_cards_learned_leaderboard_data(
        session, time_frame_start, language_filter, time_frame_end=time_frame_end
    )
    return _build_leaderboard_response(session, results, page, page_size, offset, limit)


@router.get("/leaderboard/graduated", response_model=LeaderboardResponse)
async def get_graduated_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.YEAR, description="Time frame filter"),
    period_offset: int = Query(0, description="0=current period, -1=previous, -2=two ago, etc."),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: Optional[int] = Query(None, ge=0, description="Skip this many items (used with limit)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items (used with offset)"),
    session: Session = Depends(get_session),
):
    """
    Get leaderboard of users sorted by number of cards graduated (leitner_bin >= 10).
    """
    time_frame_start, time_frame_end = get_time_frame_range(time_frame, period_offset)
    if time_frame_start is None:
        return LeaderboardResponse(entries=[], total=0, page=page, page_size=page_size, total_pages=0)
    language_filter = None
    if language_codes:
        lang_list = [lang.strip() for lang in language_codes.split(",") if lang.strip()]
        if lang_list:
            language_filter = lang_list
    results = get_graduated_leaderboard_data(
        session, time_frame_start, language_filter, time_frame_end=time_frame_end
    )
    return _build_leaderboard_response(session, results, page, page_size, offset, limit)

