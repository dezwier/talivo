"""
Endpoint for generating audio recordings for lemmas.
"""
import asyncio
import base64
import logging

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import FileResponse
from sqlmodel import Session, select

from app.core.database import get_session
from app.models.models import Lemma
from app.schemas.lemma import GenerateAudioRequest, GenerateAudioForConceptRequest
from app.services.audio_service import (
    generate_and_store_lemma_audio,
    get_audio_file_path,
)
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


@router.post("/generate")
async def generate_lemma_audio(
    request: GenerateAudioRequest,
    session: Session = Depends(get_session)
):
    """
    Ensure audio exists for a lemma and return its bytes.

    - Fast path: file already exists and `force` is false → return it directly,
      no TTS, no `X-TTS-Input-Text-Base64` header.
    - Otherwise: generate via Google Cloud TTS (using `term`/`description`/
      `language_code` overrides when supplied, falling back to lemma defaults),
      store the file, return the bytes plus an `X-TTS-Input-Text-Base64` header
      with the text TTS spoke.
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

        tts_input_text = generate_and_store_lemma_audio(session, lemma, term_override=request.term)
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
):
    """
    Generate audio for all lemmas of a concept. Used after lemma jobs complete
    so the web process (which has the volume) writes audio during the create flow.
    """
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


@router.get("/{lemma_id}")
async def get_lemma_audio(
    lemma_id: int,
    session: Session = Depends(get_session)
):
    """
    Get the audio file for a lemma. If the file is missing (e.g. worker wrote to
    a different volume), generates it on this process so it is stored on the
    web volume, then serves it.
    """
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Lemma with ID {lemma_id} not found"
        )

    default_term = (
        get_default_script_text_for_lemma(session, lemma.id)
        if lemma.id is not None
        else None
    )
    if not default_term or not lemma.language_code:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Lemma has no default script text or language code"
        )

    audio_path = get_audio_file_path(lemma_id)
    if audio_path.exists():
        return FileResponse(
            path=str(audio_path),
            media_type="audio/mpeg",
            filename=audio_path.name,
        )

    lock = _lazy_generation_lock(lemma_id)
    async with lock:
        audio_path = get_audio_file_path(lemma_id)
        if not audio_path.exists():
            logger.info(
                "Lazy-generating audio for lemma %s (missing or not on this volume)",
                lemma_id,
            )
            generate_and_store_lemma_audio(session, lemma)
            audio_path = get_audio_file_path(lemma_id)
    if not audio_path.exists():
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Audio file not found for lemma {lemma_id}",
        )

    return FileResponse(
        path=str(audio_path),
        media_type="audio/mpeg",
        filename=audio_path.name
    )

