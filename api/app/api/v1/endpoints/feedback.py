"""Public feedback endpoint for studio contact forms."""
from __future__ import annotations

import logging

from fastapi import APIRouter, HTTPException, Request
from fastapi.concurrency import run_in_threadpool

from app.schemas.feedback import FeedbackSubmitRequest, FeedbackSubmitResponse
from app.services.feedback_service import (
    FeedbackDeliveryError,
    FeedbackEmailMetadata,
    deliver_feedback_email,
)

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/feedback", tags=["feedback"])


@router.post("", response_model=FeedbackSubmitResponse)
async def submit_feedback(payload: FeedbackSubmitRequest, request: Request) -> FeedbackSubmitResponse:
    """Accept a public feedback submission and send it to support email."""
    # Honeypot: silently accept bot submissions without sending email.
    if (payload.honeypot or "").strip():
        return FeedbackSubmitResponse(ok=True)

    metadata = FeedbackEmailMetadata(
        client_ip=request.client.host if request.client else "unknown",
        user_agent=request.headers.get("user-agent", "unknown"),
        request_id=request.headers.get("X-Request-ID", "unknown"),
    )

    try:
        await run_in_threadpool(deliver_feedback_email, payload, metadata)
    except FeedbackDeliveryError as exc:
        logger.error("Feedback delivery failed: %s", exc)
        raise HTTPException(
            status_code=503,
            detail="Feedback service temporarily unavailable.",
        ) from exc

    return FeedbackSubmitResponse(ok=True)
