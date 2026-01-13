"""
Users endpoint for community features.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, Query
from sqlmodel import Session, select, func
from sqlalchemy import and_, or_
from sqlalchemy.orm import aliased
from typing import List, Optional
from collections import defaultdict
import re
from datetime import datetime, timezone, timedelta

from app.core.database import get_session
from app.models.models import User, Lemma, UserLemma, Concept
from app.schemas.auth import UserResponse
from app.schemas.leaderboard import TimeFrame, LeaderboardEntry, LeaderboardResponse
from pydantic import BaseModel


router = APIRouter(prefix="/users", tags=["users"])


def get_time_frame_start(time_frame: TimeFrame) -> Optional[datetime]:
    """Get the start datetime for a given time frame."""
    now = datetime.now(timezone.utc)
    
    if time_frame == TimeFrame.ALL_TIME:
        return None
    elif time_frame == TimeFrame.WEEK:
        # Get Monday 00:00:00 of current week
        days_since_monday = now.weekday()  # Monday is 0
        monday = now.replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=days_since_monday)
        return monday
    elif time_frame == TimeFrame.MONTH:
        # Get 1st day of current month 00:00:00
        first_day = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
        return first_day
    else:
        return None


class UserLanguageStat(BaseModel):
    """Statistics for a user's language."""
    language_code: str
    lemma_count: int
    unique_words_count: int


class UserWithStatsResponse(BaseModel):
    """User with statistics for leaderboard."""
    user: UserResponse
    top_language: Optional[str] = None  # Language code with most words
    top_language_lemma_count: int = 0
    top_language_words_count: int = 0
    total_words_learned: int = 0  # Sum of all unique words across all languages
    language_stats: List[UserLanguageStat] = []


class UsersResponse(BaseModel):
    """Response for users list."""
    users: List[UserWithStatsResponse]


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
    users = session.exec(select(User)).all()
    
    users_with_stats = []
    
    for user in users:
        # Get all lemmas for this user
        lemma_alias = aliased(Lemma)
        user_lemma_alias = aliased(UserLemma)
        
        # Query: Get lemma counts per language
        stats_query = (
            select(
                lemma_alias.language_code,
                func.count(func.distinct(user_lemma_alias.id)).label('lemma_count')
            )
            .select_from(lemma_alias)
            .join(
                user_lemma_alias,
                and_(
                    user_lemma_alias.lemma_id == lemma_alias.id,
                    user_lemma_alias.user_id == user.id
                )
            )
            .where(
                lemma_alias.term.isnot(None),
                lemma_alias.term != ""
            )
            .group_by(lemma_alias.language_code)
        )
        
        stats_results = session.exec(stats_query).all()
        
        # Get unique words count per language
        language_codes = [row.language_code for row in stats_results]
        unique_words_map: dict[str, int] = {}
        
        if language_codes:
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
                        user_lemma_alias.user_id == user.id
                    )
                )
                .where(
                    lemma_alias.term.isnot(None),
                    lemma_alias.term != ""
                )
            )
            
            words_results = session.exec(words_query).all()
            
            # Process words: split terms and count distinct words per language
            words_by_language: dict[str, set] = defaultdict(set)
            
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
        
        # Build language stats
        language_stats = []
        total_words = 0
        top_language: Optional[str] = None
        top_language_words = 0
        top_language_lemmas = 0
        
        for row in stats_results:
            lang_code = row.language_code
            lemma_count = row.lemma_count or 0
            words_count = unique_words_map.get(lang_code, 0)
            total_words += words_count
            
            language_stats.append(
                UserLanguageStat(
                    language_code=lang_code,
                    lemma_count=lemma_count,
                    unique_words_count=words_count
                )
            )
            
            # Track top language (language with most words)
            if words_count > top_language_words:
                top_language = lang_code
                top_language_words = words_count
                top_language_lemmas = lemma_count
        
        # Create user response
        user_response = UserResponse(
            id=user.id,
            username=user.username,
            email=user.email,
            lang_native=user.lang_native,
            lang_learning=user.lang_learning,
            created_at=user.created_at.isoformat(),
            full_name=user.full_name,
            image_url=user.image_url,
            leitner_max_bins=user.leitner_max_bins,
            leitner_algorithm=user.leitner_algorithm,
            leitner_interval_factor=user.leitner_interval_factor,
            leitner_interval_start=user.leitner_interval_start,
            daily_goal=user.daily_goal,
        )
        
        users_with_stats.append(
            UserWithStatsResponse(
                user=user_response,
                top_language=top_language,
                top_language_lemma_count=top_language_lemmas,
                top_language_words_count=top_language_words,
                total_words_learned=total_words,
                language_stats=language_stats
            )
        )
    
    # Sort by total words learned (descending)
    users_with_stats.sort(key=lambda x: x.total_words_learned, reverse=True)
    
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
    all_users = session.exec(select(User).order_by(User.username)).all()  # type: ignore[attr-defined]
    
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
            leitner_max_bins=user.leitner_max_bins,
            leitner_algorithm=user.leitner_algorithm,
            leitner_interval_factor=user.leitner_interval_factor,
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
    
    # Build query to count concepts per user
    # If language filter is provided, we need to join with Lemma to filter by language
    if language_filter:
        lemma_alias = aliased(Lemma)
        query = (
            select(
                Concept.user_id,
                func.count(func.distinct(Concept.id)).label('count')
            )
            .join(lemma_alias, Concept.id == lemma_alias.concept_id)  # type: ignore[attr-defined]
            .where(
                Concept.user_id.isnot(None),  # type: ignore[attr-defined]
                lemma_alias.language_code.in_(language_filter)  # type: ignore[attr-defined]
            )
            .group_by(Concept.user_id)
        )
    else:
        query = (
            select(
                Concept.user_id,
                func.count(Concept.id).label('count')
            )
            .where(Concept.user_id.isnot(None))  # type: ignore[attr-defined]
            .group_by(Concept.user_id)
        )
    
    # Apply time frame filter if not all_time
    if time_frame_start is not None:
        query = query.where(Concept.created_at >= time_frame_start)  # type: ignore[attr-defined]
    
    # Execute query to get counts
    results = session.exec(query).all()
    
    # Create a map of user_id -> count
    user_counts = {row.user_id: row.count for row in results}
    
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
    users = session.exec(select(User).where(User.id.in_(user_ids))).all()  # type: ignore[attr-defined]
    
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
                leitner_max_bins=user.leitner_max_bins,
                leitner_algorithm=user.leitner_algorithm,
                leitner_interval_factor=user.leitner_interval_factor,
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
    
    # Get all UserLemma entries with their lemma terms, filtered by time frame and language
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemma)
    
    words_query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            lemma_alias.term
        )
        .select_from(user_lemma_alias)
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .where(
            lemma_alias.term.isnot(None),
            lemma_alias.term != ""
        )
    )
    
    # Apply language filter if provided
    if language_filter:
        words_query = words_query.where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]
    
    # Apply time frame filter if not all_time
    if time_frame_start is not None:
        words_query = words_query.where(user_lemma_alias.created_time >= time_frame_start)  # type: ignore[attr-defined]
    
    words_results = session.exec(words_query).all()
    
    # Process words: split terms and count distinct words per user
    words_by_user: dict[int, set] = defaultdict(set)
    
    for row in words_results:
        user_id = row.user_id
        term = row.term
        
        # Split term by spaces and apostrophes
        words = re.split(r"[\s']+", term)
        
        # Add non-empty words (lowercased) to the set for this user
        for word in words:
            word_trimmed = word.strip().lower()
            if word_trimmed:
                words_by_user[user_id].add(word_trimmed)
    
    # Count unique words per user
    user_counts = {
        user_id: len(words_set)
        for user_id, words_set in words_by_user.items()
    }
    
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
    users = session.exec(select(User).where(User.id.in_(user_ids))).all()  # type: ignore[attr-defined]
    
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
                leitner_max_bins=user.leitner_max_bins,
                leitner_algorithm=user.leitner_algorithm,
                leitner_interval_factor=user.leitner_interval_factor,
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

