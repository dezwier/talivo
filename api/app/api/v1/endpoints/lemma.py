"""
Lemma CRUD endpoints.
"""
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.dependencies import get_redis
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import User
from app.schemas.concept import (
    CreateConceptRequest,
    GenerateLemmasForConceptsRequest,
    GenerateLemmasForConceptsJobResponse,
)
from app.schemas.lemma import (
    BatchJobStatusRequest,
    BatchJobStatusResponse,
    CreateLemmaRequest,
    JobStatusResponse,
    LemmaResponse,
    LemmaWithUserDataResponse,
    UpdateLemmaRequest,
)
from app.services import job_queue as jq
from app.services.lemma_service.batch_generation import generate_lemmas_for_concepts_batch
from app.services.lemma_service.delete import delete_lemma_for_editor
from app.services.lemma_service.endpoint import list_lemmas, list_lemmas_by_concept_id
from app.services.lemma_service.generation import job_record_to_response
from app.services.lemma_service.mutation import (
    create_lemma_for_editor,
    enqueue_lemma_generation_for_concept,
    get_lemma_by_id,
    update_lemma_for_editor,
)

router = APIRouter(prefix="/lemmas", tags=["lemmas"])


@router.get("", response_model=List[LemmaResponse])
async def get_lemmas(
    skip: int = 0,
    limit: int = 100,
    concept_id: Optional[int] = None,
    language_code: Optional[str] = None,
    session: Session = Depends(get_session),
):
    """Get lemmas with optional filtering."""
    return list_lemmas(
        session,
        skip=skip,
        limit=limit,
        concept_id=concept_id,
        language_code=language_code,
    )


@router.get("/concept/{concept_id}", response_model=List[LemmaWithUserDataResponse])
async def get_lemmas_by_concept_id(
    concept_id: int,
    native_language_code: Optional[str] = None,
    include_hidden_scripts: bool = False,
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """Get all lemmas for a concept, optionally with user progress data."""
    return list_lemmas_by_concept_id(
        session,
        concept_id=concept_id,
        native_language_code=native_language_code,
        current_user=current_user,
        include_hidden_scripts=include_hidden_scripts,
    )


@router.post("", response_model=LemmaResponse, status_code=status.HTTP_201_CREATED)
async def create_lemma(
    request: CreateLemmaRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Create a lemma for an existing concept (user-provided phrase, no LLM)."""
    return create_lemma_for_editor(session, request=request, current_user=current_user)


@router.post("/generate")
async def generate_lemmas_for_concept(
    http_request: Request,
    session: Session = Depends(get_session),
    redis=Depends(get_redis),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """
    Generate lemmas for concepts in multiple languages.

    Handles CreateConceptRequest (async queue) or GenerateLemmasForConceptsRequest.
    """
    body = await http_request.json()

    if current_user is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
        )

    if "concept_ids" in body:
        request = GenerateLemmasForConceptsRequest(**body)
        return await generate_lemmas_for_concepts_batch(
            request, session, redis, current_user
        )

    request = CreateConceptRequest(**body)
    return await enqueue_lemma_generation_for_concept(
        request=request,
        session=session,
        redis=redis,
        current_user=current_user,
    )


@router.get("/status/{job_id}", response_model=JobStatusResponse)
async def get_lemma_generation_status(
    job_id: str,
    redis=Depends(get_redis),
):
    """Get the status of a lemma generation job."""
    job_status = await jq.get_job_status(redis, job_id)
    if not job_status:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Job {job_id} not found",
        )
    return job_record_to_response(job_status)


@router.post("/status-batch", response_model=BatchJobStatusResponse)
async def get_batch_lemma_generation_status(
    request: BatchJobStatusRequest,
    redis=Depends(get_redis),
):
    """Get the status of multiple lemma generation jobs."""
    job_statuses_data = await jq.get_batch_status(redis, request.job_ids)
    return BatchJobStatusResponse(
        jobs=[job_record_to_response(record) for record in job_statuses_data]
    )


@router.get("/{lemma_id}", response_model=LemmaResponse)
async def get_lemma(
    lemma_id: int,
    session: Session = Depends(get_session),
):
    """Get a lemma by ID."""
    return get_lemma_by_id(session, lemma_id)


@router.put("/{lemma_id}", response_model=LemmaResponse)
async def update_lemma(
    lemma_id: int,
    request: UpdateLemmaRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update a lemma's translation and description."""
    return update_lemma_for_editor(
        session,
        lemma_id=lemma_id,
        request=request,
        current_user=current_user,
    )


@router.delete("/{lemma_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_lemma(
    lemma_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete a lemma and all associated user progress rows."""
    delete_lemma_for_editor(session, lemma_id=lemma_id, editor_user_id=current_user.id)
    return None
