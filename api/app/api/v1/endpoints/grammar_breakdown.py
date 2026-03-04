"""
Endpoint for grammatical breakdown of lemmas (word groups + one-sentence explanations).
"""
import logging
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Lemma, User
from app.schemas.grammar_breakdown import GrammarBreakdownResponse, GrammarBreakdownItem
from app.services.grammar_breakdown_service import get_or_create_breakdown
from app.services.subscription_service import is_user_subscriber

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/grammar-breakdown", tags=["grammar-breakdown"])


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
    Premium only.
    """
    if not is_user_subscriber(session, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Grammatical breakdown is a Premium feature",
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

    session.commit()

    return GrammarBreakdownResponse(
        breakdown=[GrammarBreakdownItem(word_group=i["word_group"], explanation=i["explanation"]) for i in items],
    )
