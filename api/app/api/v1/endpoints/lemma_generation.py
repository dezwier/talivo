"""
Lemma generation endpoint - unified endpoint for generating translations.
"""
import asyncio
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select
from sqlalchemy import func
from app.core.config import settings
from app.core.database import get_session, engine
from app.models.models import Concept, Lemma, User, Language
from app.services.subscription_service.service import is_user_subscriber
from app.core.exceptions import AuthorizationError
from app.services.concept_service import (
    generated_lemma_write_denial,
    get_daily_concept_creation_count,
    get_daily_concept_limit,
)
from app.schemas.lemma import (
    GenerateLemmaRequest,
    GenerateLemmaResponse,
    GenerateLemmasBatchRequest,
    GenerateLemmasBatchResponse,
    GenerateIpaFromPhraseRequest,
    GenerateIpaFromPhraseResponse,
    GenerateDescriptionFromPhraseRequest,
    GenerateDescriptionFromPhraseResponse,
    GenerateLemmaJobResponse,
    JobStatusResponse,
)
import logging

from app.services.llm_service import (
    call_gemini_api,
    LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS,
    LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
)
from app.services.prompt_service import (
    generate_ipa_from_phrase_prompt,
    generate_description_from_phrase_prompt,
)
from app.services.lemma_service.service import (
    validate_language_codes,
)
from app.services.lemma_service.generation import (
    run_batch_lemma_generation_sync,
)
from app.utils.text_utils import ensure_description_capitalized
from app.services import job_queue as jq
from app.core.dependencies import get_redis
from app.core.security import get_current_user, get_current_user_optional
from typing import Optional

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lemma", tags=["lemma-generation"])


def _require_generated_lemma_write(
    session: Session,
    concept_id: int,
    user_id: int,
    language_codes: list[str],
) -> None:
    denial = generated_lemma_write_denial(
        session, concept_id, user_id, language_codes
    )
    if denial:
        raise AuthorizationError(denial)


@router.post("/generate", response_model=GenerateLemmaJobResponse)
async def generate_lemma(
    request: GenerateLemmaRequest,
    session: Session = Depends(get_session),
    redis=Depends(get_redis),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """
    Generate a lemma (translation) for a term in a target language.
    
    This endpoint now queues the generation task and returns immediately.
    Use the /status endpoint to check job progress.
    
    When concept_id is set, requires authentication and consumes 1 daily quota
    if the concept already has lemmas (same as batch regenerate).
    
    Args:
        request: Request containing term, target_language, optional description, optional concept_id
    
    Returns:
        Job ID and status information
    """
    target_language_code = request.target_language.lower()
    validate_language_codes(session, [target_language_code])
    if request.concept_id is not None:
        if current_user is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Authentication required to regenerate a lemma for a concept",
            )
        concept = session.get(Concept, request.concept_id)
        if not concept:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Concept with id {request.concept_id} not found",
            )
        try:
            _require_generated_lemma_write(
                session,
                request.concept_id,
                current_user.id,
                [target_language_code],
            )
        except AuthorizationError as error:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=str(error),
            ) from error
        lemma_count = session.exec(
            select(func.count(Lemma.id)).where(Lemma.concept_id == request.concept_id)
        ).one()
        if (lemma_count or 0) > 0:
            if not getattr(current_user, "is_admin", False):
                from app.services.card_setup_service import check_can_start_setup

                check_can_start_setup(session, current_user, additional_slots=1)
    logger.info("Lemma generate: term=%r target_language=%s concept_id=%s", request.term, target_language_code, request.concept_id)
    job_id = await jq.enqueue_lemma_job(
        redis,
        term=request.term,
        target_language=target_language_code,
        description=request.description,
        attribution=request.attribution,
        concept_id=request.concept_id,
    )
    return GenerateLemmaJobResponse(
        job_id=job_id,
        status="pending",
        message="Lemma generation queued. Use /lemma/status/{job_id} to check progress."
    )


@router.post("/generate-ipa", response_model=GenerateIpaFromPhraseResponse)
async def generate_ipa_from_phrase(
    request: GenerateIpaFromPhraseRequest,
    session: Session = Depends(get_session),
):
    """
    Generate IPA pronunciation for a phrase that is already in the target language.
    """
    target_language_code = request.target_language.lower()
    validate_language_codes(session, [target_language_code])
    phrase = request.phrase.strip()
    if not phrase:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Phrase cannot be empty",
        )
    try:
        prompt = generate_ipa_from_phrase_prompt(phrase, target_language_code)
        llm_data, token_usage = call_gemini_api(prompt=prompt)
        ipa_value = llm_data.get("ipa") if isinstance(llm_data, dict) else None
        if not isinstance(ipa_value, str) or not ipa_value.strip():
            raise ValueError("LLM response missing ipa")
        return GenerateIpaFromPhraseResponse(
            ipa=ipa_value.strip(),
            token_usage=token_usage,
        )
    except HTTPException:
        raise
    except Exception as e:
        logger.error(
            "Failed to generate IPA for phrase=%r language=%s: %s",
            phrase,
            target_language_code,
            e,
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to generate IPA: {str(e)}",
        ) from e


@router.post("/generate-description", response_model=GenerateDescriptionFromPhraseResponse)
async def generate_description_from_phrase(
    request: GenerateDescriptionFromPhraseRequest,
    session: Session = Depends(get_session),
):
    """
    Generate a grammar-focused description for a phrase in the target language.
    """
    target_language_code = request.target_language.lower()
    validate_language_codes(session, [target_language_code])
    phrase = request.phrase.strip()
    if not phrase:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Phrase cannot be empty",
        )
    try:
        prompt = generate_description_from_phrase_prompt(phrase, target_language_code)
        llm_data, token_usage = call_gemini_api(prompt=prompt)
        description_value = llm_data.get("description") if isinstance(llm_data, dict) else None
        if not isinstance(description_value, str) or not description_value.strip():
            raise ValueError("LLM response missing description")
        return GenerateDescriptionFromPhraseResponse(
            description=ensure_description_capitalized(description_value.strip()),
            token_usage=token_usage,
        )
    except HTTPException:
        raise
    except Exception as e:
        logger.error(
            "Failed to generate description for phrase=%r language=%s: %s",
            phrase,
            target_language_code,
            e,
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to generate description: {str(e)}",
        ) from e


@router.get("/status/{job_id}", response_model=JobStatusResponse)
async def get_lemma_generation_status(
    job_id: str,
    redis=Depends(get_redis),
):
    """
    Get the status of a lemma generation job.
    
    Args:
        job_id: The job ID returned from /generate
    
    Returns:
        Job status including result if completed
    """
    job_status = await jq.get_job_status(redis, job_id)
    logger.info("Lemma status %s: %s", job_id, job_status.get("status") if job_status else "not_found")

    if not job_status:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Job {job_id} not found"
        )
    
    # Convert result dict to GenerateLemmaResponse if present
    result = None
    if job_status.get('result'):
        result_data = job_status['result']
        result = GenerateLemmaResponse(
            id=result_data.get('id'),
            term=result_data.get('term'),
            ipa=result_data.get('ipa'),
            description=result_data.get('description'),
            entry_kind=result_data.get('entry_kind'),
            lemma_word=result_data.get('lemma_word'),
            token_usage=result_data.get('token_usage'),
        )
    
    return JobStatusResponse(
        job_id=job_status['job_id'],
        status=job_status['status'],
        term=job_status['term'],
        target_language=job_status['target_language'],
        created_at=job_status['created_at'],
        started_at=job_status.get('started_at'),
        completed_at=job_status.get('completed_at'),
        result=result,
        error=job_status.get('error'),
    )


@router.post("/generate-batch", response_model=GenerateLemmasBatchResponse)
async def generate_lemmas_batch(
    request: GenerateLemmasBatchRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate lemmas for a term in multiple languages.
    Runs the blocking Gemini calls in a thread pool so the API stays responsive.
    Uses the authenticated user's subscription for the daily limit.
    """
    target_language_codes = [lang.lower() for lang in request.target_languages]
    validate_language_codes(session, target_language_codes)
    user_id_for_quota: int | None = None
    if request.concept_id is not None:
        concept = session.get(Concept, request.concept_id)
        if not concept:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Concept with id {request.concept_id} not found"
            )
        try:
            _require_generated_lemma_write(
                session,
                request.concept_id,
                current_user.id,
                target_language_codes,
            )
        except AuthorizationError as error:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=str(error),
            ) from error
        # Only consume quota when concept already has lemmas (add languages / regenerate).
        # Initial fill (0 lemmas) is part of "creation" and already counted at concept create.
        lemma_count = session.exec(
            select(func.count(Lemma.id)).where(Lemma.concept_id == request.concept_id)
        ).one()
        if (lemma_count or 0) > 0:
            if not getattr(current_user, "is_admin", False):
                created_today = get_daily_concept_creation_count(
                    session, current_user.id, timezone_str=current_user.timezone
                )
                limit = get_daily_concept_limit(is_user_subscriber(session, current_user.id))
                if created_today >= limit:
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail=f"Daily limit reached ({limit} cards per day). Resets at midnight in your timezone.",
                    )
                user_id_for_quota = current_user.id
    logger.info(f"Batch lemma generation (thread): term='{request.term}', languages={target_language_codes}")
    return await asyncio.to_thread(
        run_batch_lemma_generation_sync,
        request.term,
        target_language_codes,
        request.description,
        request.attribution,
        request.concept_id,
        user_id_for_quota,
        request.notify_card_ready,
    )

