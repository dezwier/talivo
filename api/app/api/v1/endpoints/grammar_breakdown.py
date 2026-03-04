"""
Endpoint for grammatical breakdown of lemmas (word groups + one-sentence explanations).
"""
import logging
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Lemma, User
from app.schemas.grammar_breakdown import (
    GrammarBreakdownResponse,
    GrammarBreakdownItem,
    GrammarBreakdownDailyQuotaResponse,
)
from app.services.concept_service import (
    get_daily_grammar_breakdown_limit,
    get_daily_grammar_breakdown_count,
    log_grammar_breakdown_for_quota,
)
from app.services.grammar_breakdown_service import get_or_create_breakdown
from app.services.subscription_service import is_user_subscriber

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/grammar-breakdown", tags=["grammar-breakdown"])


@router.get("/daily-quota", response_model=GrammarBreakdownDailyQuotaResponse)
async def get_grammar_breakdown_daily_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Get daily grammar breakdown quota (today = user's timezone).
    Free: 1/day, Subscriber: 10/day.
    """
    used_today = get_daily_grammar_breakdown_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    is_sub = is_user_subscriber(session, current_user.id)
    limit = get_daily_grammar_breakdown_limit(is_sub)
    return GrammarBreakdownDailyQuotaResponse(
        used_today=used_today,
        limit=limit,
        remaining_today=max(0, limit - used_today),
        is_subscriber=is_sub,
    )


@router.get("/{lemma_id}", response_model=GrammarBreakdownResponse)
async def get_grammar_breakdown(
    lemma_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
    explanation_language: Optional[str] = Query(
        None,
        description="Language code for explanations (default: user's native language)",
        min_length=1,
        max_length=2,
    ),
):
    """
    Get grammatical breakdown for a lemma: word groups (in lemma language) and one-sentence
    grammatical explanations in the user's (or specified) language.
    If not cached, generates via Gemini and stores the result.
    Daily quota applies: free 1/day, subscriber 10/day.
    """
    # Check daily quota before processing
    limit = get_daily_grammar_breakdown_limit(is_user_subscriber(session, current_user.id))
    used_today = get_daily_grammar_breakdown_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    if used_today >= limit:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Daily limit reached ({limit} per day). Resets at midnight in your timezone.",
        )

    lang = (explanation_language or current_user.lang_native or "").strip().lower()
    if not lang:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Explanation language is required (set in profile or pass explanation_language)",
        )

    # Minimal check: lemma exists (no concept-level access check; lemmas are not private)
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Lemma with ID {lemma_id} not found",
        )

    try:
        items = get_or_create_breakdown(
            session=session,
            lemma_id=lemma_id,
            explanation_language_code=lang,
        )
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e),
        ) from e

    log_grammar_breakdown_for_quota(session, current_user.id)
    session.commit()

    phrase_language_code = lemma.language_code
    native_translation = None
    if lemma.language_code.lower() != lang:
        native_lemma = session.exec(
            select(Lemma).where(
                Lemma.concept_id == lemma.concept_id,
                Lemma.language_code == lang,
            )
        ).first()
        if native_lemma and native_lemma.term:
            native_translation = native_lemma.term.strip()

    return GrammarBreakdownResponse(
        breakdown=[GrammarBreakdownItem(word_group=i["word_group"], explanation=i["explanation"]) for i in items],
        phrase_language_code=phrase_language_code,
        native_translation=native_translation,
    )
