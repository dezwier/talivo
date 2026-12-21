"""
Lemma generation endpoint - unified endpoint for generating translations.
"""
import logging

from fastapi import APIRouter, Depends, HTTPException, status
from lfd_llm import LimitReached
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import Concept, User
from app.schemas.lemma import (
    GenerateDescriptionFromPhraseRequest,
    GenerateDescriptionFromPhraseResponse,
    GenerateIpaFromPhraseRequest,
    GenerateIpaFromPhraseResponse,
    GenerateLemmaJobResponse,
    GenerateLemmaRequest,
    JobStatusResponse,
)
from app.services import job_queue as jq
from app.services.card_setup_service import check_can_start_setup
from app.services.concept_service import (
    user_can_generate_lemma_for_concept,
)
from app.services.lemma_service.generation import job_record_to_response
from app.services.lemma_service.service import (
    validate_language_codes,
)
from app.services.llm_service import call_llm_json
from app.services.prompt_service import (
    generate_description_from_phrase_prompt,
    generate_ipa_from_phrase_prompt,
)
from app.utils.text_utils import ensure_description_capitalized

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lemma", tags=["lemma-generation"])


@router.post("/generate", response_model=GenerateLemmaJobResponse)
async def generate_lemma(
    request: GenerateLemmaRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate a lemma (translation) for a term in a target language.

    This endpoint now queues the generation task and returns immediately.
    Use the /status endpoint to check job progress.

    Requires login and a unit of the daily quota left. With concept_id, the caller must have
    the card in their dictionary, and the lemma costs them that unit once it is made.

    Args:
        request: Request containing term, target_language, optional description, optional concept_id

    Returns:
        Job ID and status information
    """
    target_language_code = request.target_language.lower()
    validate_language_codes(session, [target_language_code])
    if request.concept_id is not None:
        concept = session.get(Concept, request.concept_id)
        if not concept:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Concept with id {request.concept_id} not found",
            )
        if not user_can_generate_lemma_for_concept(
            session, request.concept_id, current_user.id
        ):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Concept does not belong to you",
            )
    # One unit of the daily quota, charged to the caller when the lemma is made; a preview
    # without a card is not charged, but needs a unit left.
    check_can_start_setup(
        session,
        current_user,
        additional_slots=1,
        concept_ids=[request.concept_id] if request.concept_id is not None else [],
    )
    logger.info("Lemma generate: term=%r target_language=%s concept_id=%s", request.term, target_language_code, request.concept_id)
    job_id = await jq.enqueue_lemma_job(
        term=request.term,
        target_language=target_language_code,
        description=request.description,
        attribution=request.attribution,
        concept_id=request.concept_id,
        user_id=current_user.id,
    )
    return GenerateLemmaJobResponse(
        job_id=job_id,
        status="pending",
        message="Lemma generation queued. Use /lemma/status/{job_id} to check progress."
    )


@router.post("/generate-ipa", response_model=GenerateIpaFromPhraseResponse)
def generate_ipa_from_phrase(
    request: GenerateIpaFromPhraseRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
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
        llm_data, token_usage = call_llm_json(prompt, feature="lemma_ipa", user_id=current_user.id)
        ipa_value = llm_data.get("ipa") if isinstance(llm_data, dict) else None
        if not isinstance(ipa_value, str) or not ipa_value.strip():
            raise ValueError("LLM response missing ipa")
        return GenerateIpaFromPhraseResponse(
            ipa=ipa_value.strip(),
            token_usage=token_usage,
        )
    except (HTTPException, LimitReached):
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
            detail="Failed to generate IPA",
        ) from e


@router.post("/generate-description", response_model=GenerateDescriptionFromPhraseResponse)
def generate_description_from_phrase(
    request: GenerateDescriptionFromPhraseRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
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
        llm_data, token_usage = call_llm_json(prompt, feature="lemma_description", user_id=current_user.id)
        description_value = llm_data.get("description") if isinstance(llm_data, dict) else None
        if not isinstance(description_value, str) or not description_value.strip():
            raise ValueError("LLM response missing description")
        return GenerateDescriptionFromPhraseResponse(
            description=ensure_description_capitalized(description_value.strip()),
            token_usage=token_usage,
        )
    except (HTTPException, LimitReached):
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
            detail="Failed to generate description",
        ) from e


@router.get("/status/{job_id}", response_model=JobStatusResponse)
async def get_lemma_generation_status(job_id: str):
    """Status of a lemma generation job (the job_id /generate returned)."""
    job_status = await jq.get_job_status(job_id)
    if not job_status:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Job {job_id} not found")
    return job_record_to_response(job_status)
