"""Batch lemma generation enqueue (used by /lemmas/generate for concept ID lists)."""

import logging

from fastapi import HTTPException, status
from sqlalchemy import func
from sqlmodel import Session, select

from app.models.models import Concept, Lemma, User
from app.schemas.concept import GenerateLemmasForConceptsRequest, GenerateLemmasForConceptsJobResponse
from app.services import job_queue as jq
from app.services.concept_service import (
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
    user_can_edit_concept,
)
from app.services.lemma_service import validate_language_codes
from app.services.subscription_service import is_user_subscriber

logger = logging.getLogger(__name__)


async def generate_lemmas_for_concepts_batch(
    request: GenerateLemmasForConceptsRequest,
    session: Session,
    redis,
    current_user: User,
) -> GenerateLemmasForConceptsJobResponse:
    """
    Enqueue lemma generation jobs for multiple concepts (authenticated; quota + ownership enforced).
    """
    if not request.concept_ids or len(request.concept_ids) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one concept ID must be specified",
        )

    if not request.languages or len(request.languages) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one language must be specified",
        )

    language_codes = [lang.lower() for lang in request.languages]
    validate_language_codes(session, language_codes)

    concepts = []
    for concept_id in request.concept_ids:
        concept = session.get(Concept, concept_id)
        if not concept:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Concept with id {concept_id} not found",
            )
        if not user_can_edit_concept(session, concept_id, current_user.id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Concept does not belong to you",
            )
        concepts.append(concept)

    concepts_that_need_quota = []
    for concept in concepts:
        count = session.exec(
            select(func.count(Lemma.id)).where(Lemma.concept_id == concept.id)
        ).one()
        if (count or 0) > 0:
            concepts_that_need_quota.append(concept)
    is_admin = getattr(current_user, "is_admin", False)
    if not is_admin:
        created_today = get_daily_concept_creation_count(
            session, current_user.id, timezone_str=current_user.timezone
        )
        limit = get_daily_concept_limit(is_user_subscriber(session, current_user.id))
        if created_today + len(concepts_that_need_quota) > limit:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Daily limit reached ({limit} cards per day). Resets at midnight in your timezone.",
            )
        for _ in concepts_that_need_quota:
            log_concept_creation_for_quota(session, current_user.id)
        if concepts_that_need_quota:
            session.commit()

    job_ids = []
    for concept in concepts:
        term = concept.term
        description = (
            concept.description.strip()
            if concept.description and concept.description.strip()
            else None
        )
        attribution = (
            concept.attribution.strip()
            if concept.attribution and concept.attribution.strip()
            else None
        )

        if not term or not term.strip():
            logger.warning(f"Concept {concept.id} has no term, skipping")
            continue

        for lang_code in language_codes:
            try:
                job_id = await jq.enqueue_lemma_job(
                    redis,
                    term=term.strip(),
                    target_language=lang_code,
                    description=description,
                    attribution=attribution,
                    concept_id=concept.id,
                )
                job_ids.append(job_id)
                logger.info(
                    f"Enqueued job {job_id} for concept {concept.id}, language {lang_code}"
                )
            except Exception as e:
                logger.error(
                    f"Error enqueueing job for concept {concept.id}, language {lang_code}: {str(e)}"
                )
                continue

    logger.info(f"Enqueued {len(job_ids)} jobs for {len(concepts)} concepts")

    return GenerateLemmasForConceptsJobResponse(
        job_ids=job_ids,
        total_jobs=len(job_ids),
        message=f"Enqueued {len(job_ids)} lemma generation jobs. Use /lemmas/status-batch to check progress.",
    )
