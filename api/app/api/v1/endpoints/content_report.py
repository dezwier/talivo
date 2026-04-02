"""
User reports on concepts / lemmas (UGC moderation intake).
"""
import logging
from typing import Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.content_report import ContentReportCreatedResponse
from app.services.content_report_service import create_content_report

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/content-reports", tags=["content-reports"])


@router.post("", response_model=ContentReportCreatedResponse, status_code=status.HTTP_201_CREATED)
async def submit_content_report(
    concept_id: int = Form(...),
    lemma_source_id: Optional[int] = Form(None),
    lemma_target_id: Optional[int] = Form(None),
    reason_code: str = Form(...),
    reason_text: Optional[str] = Form(None),
    screenshot: Optional[UploadFile] = File(None),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Submit a content report with optional screenshot.
    Multipart: form fields + optional file field `screenshot`.
    """
    screenshot_bytes: Optional[bytes] = None
    if screenshot is not None and screenshot.filename:
        try:
            screenshot_bytes = await screenshot.read()
        except Exception as e:
            logger.warning("screenshot read failed: %s", e)
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Could not read screenshot",
            ) from e
        if len(screenshot_bytes) == 0:
            screenshot_bytes = None

    try:
        row = create_content_report(
            session,
            concept_id=concept_id,
            lemma_source_id=lemma_source_id,
            lemma_target_id=lemma_target_id,
            reported_by_user_id=current_user.id,
            reason_code=reason_code.strip(),
            reason_text=reason_text,
            screenshot_bytes=screenshot_bytes,
        )
        return ContentReportCreatedResponse(id=row.id)
    except ValueError as e:
        msg = str(e).lower()
        if "not found" in msg:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=str(e),
            ) from e
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e),
        ) from e
