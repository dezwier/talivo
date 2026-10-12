"""
Endpoint for grammatical breakdown of lemmas (word groups + one-sentence explanations).
"""
import logging
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlmodel import Session, select

from app.core.config import ADMIN_EFFECTIVE_DAILY_QUOTA
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Lemma, User, GrammarBreakdown
from app.schemas.common import ExistsResponse
from app.schemas.grammar_breakdown import (
    GrammarBreakdownResponse,
    GrammarBreakdownDailyQuotaResponse,
)
from app.services.concept_service import (
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
    user_can_edit_concept,
)
from app.services.grammar_breakdown_service.service import (
    breakdown_dicts_to_api_items,
    delete_breakdown,
    get_existing_breakdown,
    get_or_create_breakdown,
)
from app.services.lemma_service.script import get_default_script_text_for_lemma
from app.services.subscription_service.service import is_user_subscriber

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/grammar-breakdown", tags=["grammar-breakdown"])


@router.delete("/{lemma_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_grammar_breakdown(
    lemma_id: int,
    explanation_language: Optional[str] = Query(
        None,
        description="Optional explanation language code; when omitted, deletes all cached breakdowns for the lemma.",
        min_length=1,
        max_length=2,
    ),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Delete cached grammatical breakdown(s) for a lemma after phrase updates."""
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Lemma with ID {lemma_id} not found",
        )
    if not user_can_edit_concept(session, lemma.concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )

    lang = (explanation_language or "").strip().lower()
    if lang:
        delete_breakdown(session, lemma_id, lang)
    else:
        rows = session.exec(
            select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == lemma_id)
        ).all()
        for row in rows:
            session.delete(row)
        session.flush()

    session.commit()
    return None


@router.get("/daily-quota", response_model=GrammarBreakdownDailyQuotaResponse)
async def get_grammar_breakdown_daily_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Get daily grammar breakdown quota (today = user's timezone).
    Shares the daily generation limit with card creation and lemma regen.
    """
    used_today = get_daily_concept_creation_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    is_sub = is_user_subscriber(session, current_user.id)
    is_admin = getattr(current_user, "is_admin", False)
    limit = (
        ADMIN_EFFECTIVE_DAILY_QUOTA
        if is_admin
        else get_daily_concept_limit(is_sub)
    )
    return GrammarBreakdownDailyQuotaResponse(
        used_today=used_today,
        limit=limit,
        remaining_today=max(0, limit - used_today),
        is_subscriber=is_sub,
    )


@router.get("/{lemma_id}/exists", response_model=ExistsResponse)
async def get_grammar_breakdown_exists(
    lemma_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
    explanation_language: Optional[str] = Query(
        None,
        description="Language code for explanations",
        min_length=1,
        max_length=2,
    ),
):
    """Return whether a cached breakdown exists for this lemma + language (no quota consumed)."""
    lang = (explanation_language or current_user.lang_native or "").strip().lower()
    if not lang:
        return ExistsResponse(exists=False)
    existing = get_existing_breakdown(session, lemma_id, lang)
    return ExistsResponse(exists=existing is not None)


@router.get("/{lemma_id}", response_model=GrammarBreakdownResponse)
def get_grammar_breakdown(
    lemma_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
    explanation_language: Optional[str] = Query(
        None,
        description="Language code for explanations (default: user's native language)",
        min_length=1,
        max_length=2,
    ),
    only_from_db: bool = Query(
        False,
        description="If true, return from DB only (200 if cached, 404 if not); no quota. If false, generate when not cached.",
    ),
    refresh: bool = Query(
        False,
        description=(
            "If true, regenerate the cached breakdown (consumes quota). "
            "Requires edit access. The previous row is kept when generation fails."
        ),
    ),
):
    """
    Get grammatical breakdown for a lemma: lemma-language chunks or word-feature labels, plus
    one-sentence explanations in the user's (or specified) language.
    If only_from_db=true: return from DB if present (200, no quota), else 404.
    If only_from_db=false: if cached return without quota; if not cached, generate via Gemini; daily quota applies.
    """
    lang = (explanation_language or current_user.lang_native or "").strip().lower()
    if not lang:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Explanation language is required (set in profile or pass explanation_language)",
        )

    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Lemma with ID {lemma_id} not found",
        )

    def _enforce_generation_quota() -> bool:
        """Return whether the caller is an admin. Raise 403 when over the daily cap."""
        caller_is_admin = getattr(current_user, "is_admin", False)
        if caller_is_admin:
            return True
        limit = get_daily_concept_limit(is_user_subscriber(session, current_user.id))
        used_today = get_daily_concept_creation_count(
            session, current_user.id, timezone_str=current_user.timezone
        )
        if used_today >= limit:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Daily limit reached ({limit} per day). Resets at midnight in your timezone.",
            )
        return False

    # Refresh replaces the shared cache only after a new breakdown is generated.
    # only_from_db is a read and must not discard the cached row.
    if refresh and not only_from_db:
        if not user_can_edit_concept(session, lemma.concept_id, current_user.id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Concept does not belong to you",
            )
        is_admin = _enforce_generation_quota()
        try:
            items = get_or_create_breakdown(
                session=session,
                lemma_id=lemma_id,
                explanation_language_code=lang,
                force=True,
            )
        except ValueError as e:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(e),
            ) from e
        if not is_admin:
            log_concept_creation_for_quota(session, current_user.id)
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
            if native_lemma and native_lemma.id is not None:
                native_translation = get_default_script_text_for_lemma(
                    session, native_lemma.id
                )
        return GrammarBreakdownResponse(
            breakdown=breakdown_dicts_to_api_items(items),
            phrase_language_code=phrase_language_code,
            native_translation=native_translation,
        )

    is_admin = getattr(current_user, "is_admin", False)
    existing = get_existing_breakdown(session, lemma_id, lang)

    # Return cached breakdown without quota check or log
    if existing is not None:
        phrase_language_code = lemma.language_code
        native_translation = None
        if lemma.language_code.lower() != lang:
            native_lemma = session.exec(
                select(Lemma).where(
                    Lemma.concept_id == lemma.concept_id,
                    Lemma.language_code == lang,
                )
            ).first()
            if native_lemma and native_lemma.id is not None:
                native_translation = get_default_script_text_for_lemma(session, native_lemma.id)
        return GrammarBreakdownResponse(
            breakdown=breakdown_dicts_to_api_items(existing),
            phrase_language_code=phrase_language_code,
            native_translation=native_translation,
        )

    if only_from_db:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Grammar breakdown not found in cache",
        )

    # No cache: enforce quota before generating.
    is_admin = _enforce_generation_quota()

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

    if not is_admin:
        log_concept_creation_for_quota(session, current_user.id)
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
        if native_lemma and native_lemma.id is not None:
            native_translation = get_default_script_text_for_lemma(session, native_lemma.id)

    return GrammarBreakdownResponse(
        breakdown=breakdown_dicts_to_api_items(items),
        phrase_language_code=phrase_language_code,
        native_translation=native_translation,
    )
