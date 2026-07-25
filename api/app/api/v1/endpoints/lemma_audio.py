"""
Endpoint for generating audio recordings for lemmas.
"""
import asyncio
import base64
import logging
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import FileResponse
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.exceptions import ValidationError
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import Concept, Lemma, User
from app.schemas.lemma import GenerateAudioRequest, GenerateAudioForConceptRequest
from app.services.audio_service import (
    generate_and_store_lemma_audio,
    get_audio_file_path,
    language_has_tts_support,
)
from app.services.concept_service import user_can_edit_concept
from app.services.lemma_script_service import get_default_script_text_for_lemma

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lemma-audio", tags=["lemma-audio"])

# Serialize lazy generation per lemma so concurrent GETs (e.g. AVPlayer probes)
# do not each run TTS for the same missing file.
_lemma_audio_lazy_locks: dict[int, asyncio.Lock] = {}


def _lazy_generation_lock(lemma_id: int) -> asyncio.Lock:
    lock = _lemma_audio_lazy_locks.get(lemma_id)
    if lock is None:
        lock = asyncio.Lock()
        _lemma_audio_lazy_locks[lemma_id] = lock
    return lock


def _require_authenticated_user(current_user: Optional[User]) -> User:
    if current_user is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return current_user


def _require_concept_editor(
    session: Session, concept_id: int, current_user: User
) -> None:
    if not user_can_edit_concept(session, concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not authorized to modify this concept's audio",
        )


@router.post("/generate")
async def generate_lemma_audio(
    request: GenerateAudioRequest,
    session: Session = Depends(get_session),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """
    Ensure audio exists for a lemma and return its bytes.

    - Fast path: file already exists and `force` is false → return it directly,
      no TTS, no auth required, no `X-TTS-Input-Text-Base64` header.
    - Write path (missing file or `force`): requires JWT. `force` additionally
      requires concept edit permission so clients cannot overwrite shared audio
      with arbitrary TTS text using only the app API key.
    """
    lemma = session.get(Lemma, request.lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Lemma with ID {request.lemma_id} not found"
        )

    audio_path = get_audio_file_path(request.lemma_id)
    if not request.force and audio_path.exists():
        return FileResponse(
            path=str(audio_path),
            media_type="audio/mpeg",
            filename=audio_path.name,
        )

    # Any path that can write/overwrite audio requires a real user session.
    # The mobile client API key alone is not sufficient — it ships in the app.
    actor = _require_authenticated_user(current_user)
    if request.force:
        if lemma.concept_id is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Lemma has no concept",
            )
        _require_concept_editor(session, lemma.concept_id, actor)

    async with _lazy_generation_lock(request.lemma_id):
        # Re-check after the lock — a concurrent request may have just generated.
        if not request.force and audio_path.exists():
            return FileResponse(
                path=str(audio_path),
                media_type="audio/mpeg",
                filename=audio_path.name,
            )

        default_term = (
            get_default_script_text_for_lemma(session, lemma.id)
            if lemma.id is not None
            else None
        )
        term = request.term if request.term else (default_term or "")
        if not term:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Term is required (either in request or default script text)"
            )
        if not (request.language_code or lemma.language_code):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Language code is required (either in request or lemma)"
            )
        lang_code = request.language_code or lemma.language_code or ""
        if not language_has_tts_support(lang_code):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"TTS is not supported for language: {lang_code}",
            )

        try:
            tts_input_text = generate_and_store_lemma_audio(
                session, lemma, term_override=request.term
            )
        except ValidationError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc
        audio_path = get_audio_file_path(request.lemma_id)
        tts_input_header = base64.b64encode(tts_input_text.encode("utf-8")).decode("ascii")

    return FileResponse(
        path=str(audio_path),
        media_type="audio/mpeg",
        filename=audio_path.name,
        headers={"X-TTS-Input-Text-Base64": tts_input_header},
    )


@router.post("/generate-for-concept")
async def generate_audio_for_concept(
    request: GenerateAudioForConceptRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate audio for all lemmas of a concept. Used after lemma jobs complete
    so the web process (which has the volume) writes audio during the create flow.

    Requires a concept editor JWT — the client API key alone must not be enough
    to trigger bulk TTS / overwrite shared audio assets.
    """
    concept = session.get(Concept, request.concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Concept with ID {request.concept_id} not found",
        )
    _require_concept_editor(session, request.concept_id, current_user)

    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == request.concept_id).order_by(Lemma.id)
    ).all()
    if not lemmas:
        return {"generated": 0, "message": "No lemmas for concept"}
    generated = 0
    errors = []
    for lemma in lemmas:
        default_term = (
            get_default_script_text_for_lemma(session, lemma.id)
            if lemma.id is not None
            else None
        )
        if not default_term or not lemma.language_code:
            continue
        if not language_has_tts_support(lemma.language_code):
            continue
        try:
            generate_and_store_lemma_audio(session, lemma)
            generated += 1
        except Exception as e:
            logger.warning("Failed to generate audio for lemma %s: %s", lemma.id, e)
            errors.append(f"Lemma {lemma.id}: {e}")
    return {
        "generated": generated,
        "total": len(lemmas),
        "errors": errors if errors else None,
    }
