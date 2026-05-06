"""
Lemma generation endpoint - unified endpoint for generating translations.
"""
import asyncio
import os
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select
from sqlalchemy import func
from app.core.config import settings
from app.core.database import get_session, engine
from app.models.models import Concept, Lemma, User, Language
from app.models.concept_topic import ConceptTopic
from app.models.topic import Topic
from app.services.subscription_service import is_user_subscriber
from app.services.concept_service import (
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
    user_can_edit_concept,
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
    generate_lemma_system_instruction,
    generate_lemma_user_prompt,
    generate_ipa_from_phrase_prompt,
    generate_description_from_phrase_prompt,
)
from app.services.lemma_service import (
    validate_llm_lemma_data,
    create_or_update_lemma_from_llm_data,
    validate_language_codes,
)
from app.services.lemma_script_service import (
    build_script_prompt_metadata,
    validate_and_collect_script_texts,
)
from app.services import job_queue as jq
from app.core.dependencies import get_redis
from app.core.security import get_current_user, get_current_user_optional
from typing import Optional

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lemma", tags=["lemma-generation"])


def _should_generate_audio() -> bool:
    """Generate audio only outside local/dev environments."""
    env = (os.getenv("ENVIRONMENT", "production") or "").strip().lower()
    return env not in ("development", "dev", "local")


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
        if not user_can_edit_concept(session, request.concept_id, current_user.id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Concept does not belong to you",
            )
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
                log_concept_creation_for_quota(session, current_user.id)
                session.commit()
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
            description=description_value.strip(),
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


def _run_batch_lemma_generation_sync(
    term: str,
    target_language_codes: list,
    description: str | None,
    attribution: str | None,
    concept_id: int | None,
    user_id: int | None = None,
    notify_card_ready: bool = True,
    generate_audio: bool = True,
    schedule_grammar_breakdown_prefill_enabled: bool = True,
) -> GenerateLemmasBatchResponse:
    """Sync batch lemma generation (run in thread pool so API event loop is not blocked).
    Quota is only passed when concept already had lemmas (caller checks); initial fill is part of creation."""
    if concept_id is not None and user_id is not None:
        try:
            with Session(engine) as session:
                log_concept_creation_for_quota(session, user_id)
                session.commit()
            logger.info("Logged concept creation for quota (concept_id=%s, user_id=%s)", concept_id, user_id)
        except Exception as e:
            logger.exception("Failed to log concept creation for quota: %s", e)
            raise

    topic_description = None
    if concept_id is not None:
        with Session(engine) as session:
            concept_topic = session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == concept_id).limit(1)
            ).first()
            if concept_topic:
                topic = session.get(Topic, concept_topic.topic_id)
                if topic and topic.description and topic.description.strip():
                    topic_description = topic.description.strip()

    generated_lemmas = []
    total_prompt_tokens = 0
    total_output_tokens = 0
    total_cost_usd = 0.0
    model_name = None
    for target_language_code in target_language_codes:
        try:
            with Session(engine) as session:
                language = session.get(Language, target_language_code)
                if language is None:
                    raise ValueError(f"Invalid language code: {target_language_code}")
                script_prompt_metadata = build_script_prompt_metadata(session, target_language_code)
            system_instruction = generate_lemma_system_instruction(
                term=term,
                description=description,
                attribution=attribution,
                topic_description=topic_description,
                has_gender=language.has_gender,
                has_multiple_articles=language.has_multiple_articles,
            )
            user_prompt = generate_lemma_user_prompt(
                target_language=target_language_code,
                scripts=script_prompt_metadata,
                has_gender=language.has_gender,
                has_multiple_articles=language.has_multiple_articles,
            )
            llm_data, token_usage = call_gemini_api(
                prompt=user_prompt,
                system_instruction=system_instruction,
                max_output_tokens=LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
                timeout_seconds=LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS,
                log_context=f"concept_id={concept_id} term={term!r} language={target_language_code}",
            )
            total_prompt_tokens += token_usage.get('prompt_tokens', 0)
            total_output_tokens += token_usage.get('output_tokens', 0)
            total_cost_usd += token_usage.get('cost_usd', 0.0)
            if model_name is None:
                model_name = token_usage.get('model_name', settings.gemini_model)
            try:
                validate_llm_lemma_data(
                    llm_data,
                    target_language_code,
                    has_gender=language.has_gender,
                    has_multiple_articles=language.has_multiple_articles,
                )
            except ValueError as e:
                logger.error(f"Validation error for {target_language_code}: {str(e)}")
                continue
            with Session(engine) as session:
                script_texts, default_script_code = validate_and_collect_script_texts(
                    session=session,
                    language_code=target_language_code,
                    llm_data=llm_data,
                )
            if concept_id is not None:
                with Session(engine) as session:
                    try:
                        lemma = create_or_update_lemma_from_llm_data(
                            session=session,
                            concept_id=concept_id,
                            language_code=target_language_code,
                            llm_data=llm_data,
                            replace_existing=True,
                            schedule_grammar_breakdown_prefill_enabled=schedule_grammar_breakdown_prefill_enabled,
                        )
                        if generate_audio and _should_generate_audio():
                            try:
                                from app.services.audio_service import generate_and_store_lemma_audio
                                generate_and_store_lemma_audio(session, lemma)
                            except Exception as audio_err:
                                logger.warning(
                                    "Failed to generate audio for lemma %s (%s): %s",
                                    lemma.id, target_language_code, audio_err,
                                )
                    except HTTPException:
                        raise
                    except Exception as e:
                        logger.error(f"Failed to save lemma for language {target_language_code}: {str(e)}")
                        continue
            generated_lemmas.append(GenerateLemmaResponse(
                term=script_texts.get(default_script_code),
                ipa=llm_data.get('ipa'),
                description=llm_data.get('description'),
                entry_kind=llm_data.get('entry_kind'),
                lemma_word=llm_data.get('lemma_word'),
                token_usage=token_usage
            ))
        except Exception as e:
            logger.error(f"Failed to generate lemma for language {target_language_code}: {str(e)}")
    logger.info(f"Batch lemma generation completed. Generated {len(generated_lemmas)}/{len(target_language_codes)} lemmas. Cost: ${total_cost_usd:.6f}")
    # Write card_ready notification and send push when ready (same as queue path).
    # Suppressed when notify_card_ready is false (e.g. dictionary batch run uses batch_ready only).
    if notify_card_ready and concept_id is not None and generated_lemmas:
        try:
            from app.services.push_service import send_card_ready_push
            with Session(engine) as session:
                send_card_ready_push(session, concept_id, term)
        except Exception as push_err:
            logger.warning("Notification/push after batch lemma completion failed: %s", push_err)
    return GenerateLemmasBatchResponse(
        lemmas=generated_lemmas,
        total_token_usage={
            'prompt_tokens': total_prompt_tokens,
            'output_tokens': total_output_tokens,
            'total_tokens': total_prompt_tokens + total_output_tokens,
            'cost_usd': total_cost_usd,
            'model_name': model_name or settings.gemini_model
        }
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
        if not user_can_edit_concept(session, request.concept_id, current_user.id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Concept does not belong to you",
            )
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
        _run_batch_lemma_generation_sync,
        request.term,
        target_language_codes,
        request.description,
        request.attribution,
        request.concept_id,
        user_id_for_quota,
        request.notify_card_ready,
    )

