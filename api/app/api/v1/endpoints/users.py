"""
Users endpoint for community features.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends
from sqlmodel import Session, select, func
from sqlalchemy import and_
from sqlalchemy.orm import aliased
from typing import List, Optional
from collections import defaultdict
import re

from app.core.database import get_session
from app.models.models import User, Lemma, UserLemma
from app.schemas.auth import UserResponse
from pydantic import BaseModel


router = APIRouter(prefix="/users", tags=["users"])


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

