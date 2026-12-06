"""
Endpoint for generating audio recordings for lemmas.
"""
import asyncio
import logging

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import FileResponse, JSONResponse, Response
from sqlmodel import Session, select

from app.core.database import get_session
from app.models.models import Lemma
from app.schemas.lemma import GenerateAudioRequest, GenerateAudioForConceptRequest
from app.services import job_queue as jq
from app.services.audio_service import (
    get_audio_file_path,
    language_has_tts_support,
    lemma_audio_bytes,
    lemma_has_audio,
)
from app.services.object_storage import object_storage_enabled
from app.services.lemma_service.script import get_default_script_text_for_lemma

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


def _existing_audio_response(lemma_id: int, headers: dict[str, str] | None = None):
    existing = lemma_audio_bytes(lemma_id)
    if existing:
        return Response(content=existing, media_type="audio/mpeg", headers=headers)
    if not object_storage_enabled():
        audio_path = get_audio_file_path(lemma_id)
        if audio_path.exists():
            return FileResponse(
                path=str(audio_path),
                media_type="audio/mpeg",
                filename=audio_path.name,
                headers=headers,
            )
    return None


@router.post("/generate")
async def generate_lemma_audio(
    request: GenerateAudioRequest,
    session: Session = Depends(get_session),
):
    """
    Ensure audio exists for a lemma.

    - Fast path: file already exists and `force` is false → return bytes.
    - Cache miss (or `force`): enqueue TTS on the job queue and return 202 + job_id
      (poll GET /lemma-audio/status/{job_id}).
    """
    lemma = session.get(Lemma, request.lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Lemma with ID {request.lemma_id} not found"
        )

    if not request.force and lemma_has_audio(request.lemma_id, lemma):
        hit = _existing_audio_response(request.lemma_id)
        if hit is not None:
            return hit

    async with _lazy_generation_lock(request.lemma_id):
        if not request.force and lemma_has_audio(request.lemma_id, lemma):
            hit = _existing_audio_response(request.lemma_id)
            if hit is not None:
                return hit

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

        job_id = await jq.enqueue_lemma_audio_job(
            request.lemma_id,
            term_override=request.term,
            force=request.force,
        )
        return JSONResponse(
            status_code=status.HTTP_202_ACCEPTED,
            content={"job_id": job_id, "status": "pending", "lemma_id": request.lemma_id},
        )


@router.get("/status/{job_id}")
async def get_lemma_audio_job_status(
    job_id: str,
):
    """Poll a lemma-audio job's status."""
    job_status = await jq.get_job_status(job_id)
    if not job_status:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Job {job_id} not found",
        )
    return job_status


@router.post("/generate-for-concept")
async def generate_audio_for_concept(
    request: GenerateAudioForConceptRequest,
    session: Session = Depends(get_session),
):
    """
    Queue audio for every lemma of a concept that has none yet; returns the job ids at once.
    """
    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == request.concept_id).order_by(Lemma.id)
    ).all()
    if not lemmas:
        return {"generated": 0, "queued": 0, "message": "No lemmas for concept"}

    queued: list[str] = []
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
        if lemma.id is not None and lemma_has_audio(lemma.id, lemma):
            continue
        try:
            if lemma.id is not None:
                queued.append(await jq.enqueue_lemma_audio_job(lemma.id))
        except Exception as e:
            logger.warning("Failed to queue audio for lemma %s: %s", lemma.id, e)
            errors.append(f"Lemma {lemma.id}: {e}")
    return {
        "generated": 0,  # always queued now; kept for the response contract
        "queued": len(queued),
        "job_ids": queued or None,
        "total": len(lemmas),
        "errors": errors if errors else None,
    }
