"""
Endpoint for generating audio recordings for lemmas.
"""
import asyncio
import base64
import logging

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import FileResponse, Response
from sqlmodel import Session, select

from app.core.database import get_session
from app.models.models import Lemma
from app.schemas.lemma import GenerateAudioRequest, GenerateAudioForConceptRequest
from app.services.audio_service import (
    generate_and_store_lemma_audio,
    get_audio_file_path,
    language_has_tts_support,
    lemma_audio_bytes,
    lemma_has_audio,
)
from app.services.object_storage import object_storage_enabled
from app.core.exceptions import ValidationError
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

    if not request.force and lemma_has_audio(request.lemma_id, lemma):
        existing = lemma_audio_bytes(request.lemma_id)
        if existing:
            return Response(content=existing, media_type="audio/mpeg")
        if not object_storage_enabled():
            audio_path = get_audio_file_path(request.lemma_id)
            if audio_path.exists():
                return FileResponse(
                    path=str(audio_path),
                    media_type="audio/mpeg",
                    filename=audio_path.name,
                )

    async with _lazy_generation_lock(request.lemma_id):
        # Re-check after the lock — a concurrent request may have just generated.
        if not request.force and lemma_has_audio(request.lemma_id, lemma):
            existing = lemma_audio_bytes(request.lemma_id)
            if existing:
                return Response(content=existing, media_type="audio/mpeg")
            if not object_storage_enabled():
                audio_path = get_audio_file_path(request.lemma_id)
                if audio_path.exists():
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
            tts_input_text = generate_and_store_lemma_audio(session, lemma, term_override=request.term)
        except ValidationError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc
        tts_input_header = base64.b64encode(tts_input_text.encode("utf-8")).decode("ascii")
        headers = {"X-TTS-Input-Text-Base64": tts_input_header}
        stored = lemma_audio_bytes(request.lemma_id)
        if stored:
            return Response(content=stored, media_type="audio/mpeg", headers=headers)
        if not object_storage_enabled():
            audio_path = get_audio_file_path(request.lemma_id)
            if audio_path.exists():
                return FileResponse(
                    path=str(audio_path),
                    media_type="audio/mpeg",
                    filename=audio_path.name,
                    headers=headers,
                )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Audio was generated but could not be read",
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

