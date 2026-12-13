"""
Endpoint for generating audio recordings for lemmas.
"""
import logging
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import JSONResponse, Response
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import Lemma, User
from app.schemas.lemma import GenerateAudioForConceptRequest, GenerateAudioRequest
from app.services import job_queue as jq
from app.services.ai_model_service import user_model_order
from app.services.audio_service import language_has_tts_support
from app.services.concept_service import user_can_edit_concept, user_can_read_concept
from app.services.lemma_service.audio_clips import clip_bytes, clips_for, get_clip, spoken_texts

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lemma-audio", tags=["lemma-audio"])

@router.post("/generate")
async def generate_lemma_audio(
    request: GenerateAudioRequest,
    session: Session = Depends(get_session),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """
    Ensure audio exists for a lemma: the clip of the text the caller is shown (the version of
    their text model, lemma_service/audio_clips.py).

    - Fast path: that clip exists and `force` is false → return bytes.
    - Cache miss (or `force`): enqueue TTS on the job queue and return 202 + job_id
      (poll GET /lemma-audio/status/{job_id}).
    - An existing clip is returned to anyone. Making one needs a signed-in user who can see
      the card; `force` (replace the clip learners hear) and `term` (what is spoken instead
      of the text) are the card's editors' only.
    """
    lemma = session.get(Lemma, request.lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Lemma with ID {request.lemma_id} not found"
        )

    shown = spoken_texts(session, [lemma.id], user_model_order(current_user, "text")).get(lemma.id)
    if not request.force:
        clip = get_clip(session, lemma.id, shown)
        existing = clip_bytes(clip) if clip is not None else None
        if existing:
            return Response(content=existing, media_type="audio/mpeg")

    # Making a clip costs TTS and is what every learner hears: signed in, for a card they can see.
    if current_user is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    is_editor = user_can_edit_concept(session, lemma.concept_id, current_user.id)
    if request.force and not is_editor:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only the card's editors can replace its audio")
    if not is_editor and not user_can_read_concept(session, lemma.concept_id, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This card is not yours to make audio for",
        )
    # Only an editor chooses the spoken text; anyone else gets the lemma's own.
    term_override = request.term if is_editor else None

    if not (term_override or shown):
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
        term_override=term_override,
        force=request.force,
        text=shown,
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
    current_user: User = Depends(get_current_user),
):
    """
    Queue audio for every lemma of a concept whose text (as the caller is shown it) has no clip yet; returns the job ids at once.
    For a card the user can see.
    """
    if not user_can_read_concept(session, request.concept_id, current_user):
        return {"generated": 0, "queued": 0, "message": "No lemmas for concept"}
    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == request.concept_id).order_by(Lemma.id)
    ).all()
    if not lemmas:
        return {"generated": 0, "queued": 0, "message": "No lemmas for concept"}

    order = user_model_order(current_user, "text")
    shown = spoken_texts(session, [lemma.id for lemma in lemmas], order)
    have = clips_for(session, shown)
    queued: list[str] = []
    errors = []
    for lemma in lemmas:
        if lemma.id is None or not shown.get(lemma.id) or lemma.id in have:
            continue
        if not language_has_tts_support(lemma.language_code or ""):
            continue
        try:
            queued.append(await jq.enqueue_lemma_audio_job(lemma.id, text=shown[lemma.id]))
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
