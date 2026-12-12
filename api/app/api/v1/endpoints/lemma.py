"""
Lemma CRUD endpoints.
"""
from typing import List, Optional

from fastapi import APIRouter, Depends, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import User
from app.schemas.concept import (
    GenerateLemmasForConceptsJobResponse,
    GenerateLemmasForConceptsRequest,
)
from app.schemas.lemma import (
    CreateLemmaRequest,
    LemmaResponse,
    LemmaWithUserDataResponse,
    UpdateLemmaRequest,
)
from app.services.lemma_service.batch_generation import generate_lemmas_for_concepts_batch
from app.services.lemma_service.delete import delete_lemma_for_editor
from app.services.lemma_service.endpoint import list_lemmas_by_concept_id
from app.services.lemma_service.mutation import create_lemma_for_editor, update_lemma_for_editor

router = APIRouter(prefix="/lemmas", tags=["lemmas"])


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


@router.post("/generate", response_model=GenerateLemmasForConceptsJobResponse)
async def generate_lemmas_for_concept(
    request: GenerateLemmasForConceptsRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Queue lemma generation for the caller's concepts in several languages (quota applies)."""
    return await generate_lemmas_for_concepts_batch(request, session, current_user)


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
