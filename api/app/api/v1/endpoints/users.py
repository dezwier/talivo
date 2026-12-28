"""
Users endpoint for community features.
"""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.auth import PublicUserResponse
from app.schemas.language import FirstLearnerResponse
from app.schemas.leaderboard import (
    LeaderboardEntry,
    LeaderboardResponse,
    Subject,
    TimeFrame,
)
from app.schemas.streak import StreaksResponse
from app.schemas.trophy import TrophiesResponse, TrophyResponse
from app.services.first_learner_service import first_learner
from app.services.subscription_service import get_subscriber_user_ids
from app.services.user_service import (
    DAY_STREAK_MINUTES,
    count_users,
    get_graduated_leaderboard_data,
    get_learning_leaderboard_data,
    get_time_frame_range,
    get_trophies_for_user,
    get_users_by_ids,
    list_users_sorted_by_username,
    public_user_response,
    streaks_for,
)

router = APIRouter(prefix="/users", tags=["users"])

@router.get("/{user_id:int}", response_model=PublicUserResponse)
def get_user_by_id(
    user_id: int,
    session: Session = Depends(get_session),
):
    user = session.get(User, user_id)
    if not user:
        from fastapi import HTTPException, status
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    subscriber_ids = get_subscriber_user_ids(session, [user.id])
    return public_user_response(user, is_subscriber=user.id in subscriber_ids)


@router.get("/me/first-learner", response_model=FirstLearnerResponse)
def get_my_first_learner(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Whether the user is the first with their languages, whose cards the nightly jobs still make."""
    languages, pair = first_learner(session, current_user)
    return FirstLearnerResponse(languages=languages, pair=pair)


def _trophy_response(t) -> TrophyResponse:
    return TrophyResponse(
        id=t.id,
        category=t.category,
        subject=t.subject,
        period_type=t.period_type,
        period_start=t.period_start.date().isoformat(),
        language_code=t.language_code,
        rank=t.rank,
    )


@router.get("/me/trophies", response_model=TrophiesResponse)
def get_my_trophies(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get trophies for the authenticated user."""
    trophies = get_trophies_for_user(session, current_user.id)
    return TrophiesResponse(
        trophies=[
_trophy_response(t) for t in trophies
        ]
    )


@router.get("/{user_id:int}/trophies", response_model=TrophiesResponse)
def get_user_trophies(
    user_id: int,
    session: Session = Depends(get_session),
):
    """Get trophies for a user (public, for profile drawer)."""
    trophies = get_trophies_for_user(session, user_id)
    return TrophiesResponse(
        trophies=[
_trophy_response(t) for t in trophies
        ]
    )


def _streaks_response(session: Session, user: User) -> StreaksResponse:
    streaks = streaks_for(session, user)
    return StreaksResponse(
        answer_streak=streaks.answer_streak,
        answer_streak_best=streaks.answer_streak_best,
        day_streak=streaks.day_streak,
        day_streak_best=streaks.day_streak_best,
        day_streak_minutes=DAY_STREAK_MINUTES,
        practiced_today=streaks.practiced_today,
        minutes_today=streaks.minutes_today,
    )


@router.get("/me/streaks", response_model=StreaksResponse)
def get_my_streaks(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """The authenticated user's answer and day streaks."""
    return _streaks_response(session, current_user)


@router.get("/{user_id:int}/streaks", response_model=StreaksResponse)
def get_user_streaks(
    user_id: int,
    session: Session = Depends(get_session),
):
    """A user's answer and day streaks (public, for the profile drawer)."""
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    return _streaks_response(session, user)


@router.get("/list", response_model=LeaderboardResponse)
def get_all_users_list(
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
    if offset is not None and limit is not None:
        start_idx = offset
        page_size = limit
        page = (offset // limit) + 1 if limit else 1
    else:
        start_idx = (page - 1) * page_size
    total = count_users(session)
    paginated_users = list_users_sorted_by_username(
        session,
        offset=start_idx,
        limit=page_size,
    )
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    subscriber_ids = get_subscriber_user_ids(session, [u.id for u in paginated_users])

    # Create leaderboard entries (using rank as index)
    leaderboard_entries = []
    for idx, user in enumerate(paginated_users, start=start_idx + 1):
        user_response = public_user_response(
            user, is_subscriber=user.id in subscriber_ids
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


def _parse_language_filter(language_codes: Optional[str]) -> Optional[list[str]]:
    if not language_codes:
        return None
    lang_list = [lang.strip() for lang in language_codes.split(",") if lang.strip()]
    return lang_list or None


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
            user_response = public_user_response(
                user, is_subscriber=user.id in subscriber_ids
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


@router.get("/leaderboard/learning-words", response_model=LeaderboardResponse)
def get_learning_words_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.YEAR, description="Time frame filter"),
    period_offset: int = Query(
        0, ge=-600, le=600, description="0=current period, -1=previous, -2=two ago, etc."
    ),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    subject: Subject = Query(Subject.WORDS, description="What is counted: words, or symbols, phrases or rules (cards)"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: Optional[int] = Query(None, ge=0, description="Skip this many items (used with limit)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items (used with offset)"),
    session: Session = Depends(get_session),
):
    """Leaderboard of unique words on learning and graduated cards practiced in the period
    (for symbols, phrases and rules: of the cards themselves)."""
    time_frame_start, time_frame_end = get_time_frame_range(time_frame, period_offset)
    if time_frame_start is None:
        return LeaderboardResponse(entries=[], total=0, page=page, page_size=page_size, total_pages=0)
    results = get_learning_leaderboard_data(
        session,
        subject.value,
        time_frame_start,
        _parse_language_filter(language_codes),
        time_frame_end=time_frame_end,
    )
    return _build_leaderboard_response(session, results, page, page_size, offset, limit)


@router.get("/leaderboard/graduated-words", response_model=LeaderboardResponse)
def get_graduated_words_leaderboard(
    time_frame: TimeFrame = Query(TimeFrame.YEAR, description="Time frame filter"),
    period_offset: int = Query(
        0, ge=-600, le=600, description="0=current period, -1=previous, -2=two ago, etc."
    ),
    language_codes: Optional[str] = Query(None, description="Comma-separated language codes to filter by"),
    subject: Subject = Query(Subject.WORDS, description="What is counted: words, or symbols, phrases or rules (cards)"),
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: Optional[int] = Query(None, ge=0, description="Skip this many items (used with limit)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items (used with offset)"),
    session: Session = Depends(get_session),
):
    """Leaderboard of unique words on cards that graduated in the period (for symbols, phrases and
    rules: of the cards themselves)."""
    time_frame_start, time_frame_end = get_time_frame_range(time_frame, period_offset)
    if time_frame_start is None:
        return LeaderboardResponse(entries=[], total=0, page=page, page_size=page_size, total_pages=0)
    results = get_graduated_leaderboard_data(
        session,
        subject.value,
        time_frame_start,
        _parse_language_filter(language_codes),
        time_frame_end=time_frame_end,
    )
    return _build_leaderboard_response(session, results, page, page_size, offset, limit)

