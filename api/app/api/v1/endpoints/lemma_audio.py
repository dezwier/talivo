"""
Endpoint for generating audio recordings for lemmas.
"""
import asyncio
import base64
import logging

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import FileResponse, JSONResponse, Response
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.dependencies import get_redis
from app.core.exceptions import AuthorizationError, NotFoundError
from app.core.security import get_current_user
from app.models.models import Concept, Lemma, User
from app.schemas.lemma import GenerateAudioRequest, GenerateAudioForConceptRequest
from app.services import job_queue as jq
from app.services.audio_service import (
    generate_and_store_lemma_audio,
    get_audio_file_path,
    language_has_tts_support,
    lemma_audio_bytes,
    lemma_has_audio,
    spoken_term_override_for_generation,
)
from app.services.concept_service.acl import user_can_edit_concept
from app.services.object_storage import object_storage_enabled
from app.core.exceptions import ValidationError
from app.services.lemma_service.script import (
    get_default_script_text_for_lemma,
    get_pronunciation_script_text_for_lemma,
)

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
    redis=Depends(get_redis),
    current_user: User = Depends(get_current_user),
):
    """
    Ensure audio exists for a lemma.

    - Fast path: file already exists and `force` is false → return bytes.
    - Cache miss (or `force`) with Redis: enqueue ARQ TTS and return 202 + job_id.
    - Cache miss without Redis: generate synchronously (local/dev).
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

        # Client `term` is spoken only by an editor. Lesson playback sends the
        # card text for every learner; that must not replace the shared file.
        term_override = spoken_term_override_for_generation(
            session,
            user_id=int(current_user.id),
            lemma=lemma,
            force=request.force,
            term=request.term,
        )
        default_term = (
            get_default_script_text_for_lemma(session, lemma.id)
            if lemma.id is not None
            else None
        )
        pronunciation_term = (
            get_pronunciation_script_text_for_lemma(session, lemma.id)
            if lemma.id is not None
            else None
        )
        if not (
            term_override
            or (default_term or "").strip()
            or (pronunciation_term or "").strip()
        ):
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
            redis,
            request.lemma_id,
            term_override=term_override,
            force=request.force,
        )
        if job_id is not None:
            return JSONResponse(
                status_code=status.HTTP_202_ACCEPTED,
                content={"job_id": job_id, "status": "pending", "lemma_id": request.lemma_id},
            )

        try:
            tts_input_text = generate_and_store_lemma_audio(
                session, lemma, term_override=term_override
            )
        except ValidationError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc
        tts_input_header = base64.b64encode(tts_input_text.encode("utf-8")).decode("ascii")
        headers = {"X-TTS-Input-Text-Base64": tts_input_header}
        stored = _existing_audio_response(request.lemma_id, headers=headers)
        if stored is not None:
            return stored
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Audio was generated but could not be read",
        )


@router.get("/status/{job_id}")
async def get_lemma_audio_job_status(
    job_id: str,
    redis=Depends(get_redis),
):
    """Poll ARQ lemma-audio job status."""
    job_status = await jq.get_job_status(redis, job_id)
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
    redis=Depends(get_redis),
    current_user: User = Depends(get_current_user),
):
    """
    Generate audio for all lemmas of a concept. With Redis, enqueues ARQ jobs
    and returns immediately. Without Redis, generates synchronously (local/dev).
    """
    concept = session.get(Concept, request.concept_id)
    if concept is None:
        raise NotFoundError(f"Concept with ID {request.concept_id} not found")
    if current_user.id is None or not user_can_edit_concept(
        session, request.concept_id, int(current_user.id)
    ):
        raise AuthorizationError("Cannot generate audio for this concept")

    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == request.concept_id).order_by(Lemma.id)
    ).all()
    if not lemmas:
        return {"generated": 0, "queued": 0, "message": "No lemmas for concept"}

    queued: list[str] = []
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
        if lemma.id is not None and lemma_has_audio(lemma.id, lemma):
            continue
        try:
            job_id = await jq.enqueue_lemma_audio_job(redis, lemma.id) if lemma.id else None
            if job_id is not None:
                queued.append(job_id)
                continue
            generate_and_store_lemma_audio(session, lemma)
            generated += 1
        except Exception as e:
            logger.warning("Failed to generate audio for lemma %s: %s", lemma.id, e)
            errors.append(f"Lemma {lemma.id}: {e}")
    return {
        "generated": generated,
        "queued": len(queued),
        "job_ids": queued or None,
        "total": len(lemmas),
        "errors": errors if errors else None,
    }
