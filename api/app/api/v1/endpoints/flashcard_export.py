"""
Flashcard export quota, and the synchronous PDF export of app builds from before export jobs.

`POST /pdf` no longer prints in the API: it queues the same job as `POST /flashcard-exports`,
waits for the worker to print it, and answers with the PDF. Headless Chromium and the card
photos take gigabytes, and the worker runs at most two exports at a time.
Free users: 1 export per week; subscribers: unlimited.
"""
import asyncio
import logging
import time

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import Response
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import FlashcardExport, User
from app.schemas.flashcard import ExportQuotaResponse, FlashcardExportRequest
from app.services.concept_service import (
    get_weekly_export_count,
    get_weekly_export_limit,
    user_this_week_utc_range,
)
from app.services.flashcard_export_service import exports, files
from app.services.subscription_service import is_user_subscriber

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/flashcard-export", tags=["flashcard-export"])


@router.get("/quota", response_model=ExportQuotaResponse)
def get_export_quota(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Get weekly flashcard export quota. Subscribers and admins get unlimited
    (limit/remaining_this_week/resets_at null).
    """
    if is_user_subscriber(session, current_user.id) or getattr(
        current_user, "is_admin", False
    ):
        return ExportQuotaResponse(
            exported_this_week=0,
            limit=None,
            remaining_this_week=None,
            resets_at=None,
        )
    exported = get_weekly_export_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    limit = get_weekly_export_limit(False)
    assert limit is not None
    start_naive, end_naive = user_this_week_utc_range(current_user.timezone)
    resets_at = end_naive.isoformat() + "Z"
    return ExportQuotaResponse(
        exported_this_week=exported,
        limit=limit,
        remaining_this_week=max(0, limit - exported),
        resets_at=resets_at,
    )


# How long an old app's request waits for the worker; past it the export stays in the
# user's history and finishes there.
WAIT_SECONDS = 300
POLL_SECONDS = 1.0


async def _pause() -> None:
    await asyncio.sleep(POLL_SECONDS)


def _status(session: Session, export: FlashcardExport) -> str:
    session.refresh(export)
    return exports.describe([export])[0]["status"]


@router.post("/pdf")
async def export_flashcards_pdf(
    request: FlashcardExportRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Export flashcards as a PDF in one request (app builds from before `/flashcard-exports`).
    The worker prints it; this waits up to WAIT_SECONDS and answers 504 if it is still running.
    """
    try:
        export = await run_in_threadpool(
            exports.create_export,
            session,
            current_user,
            concept_ids=request.concept_ids,
            languages_front=request.languages_front,
            languages_back=request.languages_back,
            arrange_for_a4=request.arrange_for_a4,
            include_title_card=request.include_title_card,
            learning_script_codes=request.learning_script_codes,
            topic_id=request.topic_id,
            landscape=request.landscape,
        )
    except exports.ExportRefused as e:
        raise HTTPException(status_code=e.status_code, detail=e.detail) from e

    deadline = time.monotonic() + WAIT_SECONDS
    while (state := await run_in_threadpool(_status, session, export)) in ("queued", "running"):
        if time.monotonic() >= deadline:
            raise HTTPException(
                status_code=status.HTTP_504_GATEWAY_TIMEOUT,
                detail="The export is still being prepared",
            )
        await _pause()

    pdf = await run_in_threadpool(files.read_pdf, export.file_key) if state == "ready" else None
    if pdf is None:
        logger.warning("Flashcard export %s ended %s without a file", export.id, state)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Export failed",
        )
    return Response(
        content=pdf,
        media_type=files.PDF_CONTENT_TYPE,
        headers={"Content-Disposition": f"attachment; filename={exports.filename_for(export)}"},
    )
