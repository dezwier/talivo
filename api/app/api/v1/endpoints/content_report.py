"""
User reports on concepts / lemmas (UGC report intake).
"""
import logging
from typing import Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile, status
from fastapi.responses import FileResponse
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import ContentReport, User
from app.utils.assets_utils import resolve_local_asset_path
from app.schemas.content_report import ContentReportCreatedResponse, ContentReportMeResponse
from app.services.content_report_service.service import (
    ERR_PENDING_REPORT_EXISTS,
    cancel_report_if_new,
    create_content_report,
    get_latest_content_report_for_user_concept,
    get_latest_user_report_for_user_target,
)

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/content-reports", tags=["content-reports"])


@router.get("/me", response_model=Optional[ContentReportMeResponse])
async def get_my_content_report_for_concept(
    concept_id: Optional[int] = Query(None, ge=1, description="Concept id (card reports)"),
    reported_user_id: Optional[int] = Query(None, ge=1, description="Reported user id (user reports)"),
    report_target_type: str = Query("card", description="card | user"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Latest content report by the current user for this concept, or null if none.
    """
    if report_target_type == "user":
        if reported_user_id is None:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="reported_user_id is required")
        row = get_latest_user_report_for_user_target(
            session,
            reported_by_user_id=current_user.id,
            reported_user_id=reported_user_id,
        )
    else:
        if concept_id is None:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="concept_id is required")
        row = get_latest_content_report_for_user_concept(
            session,
            reported_by_user_id=current_user.id,
            concept_id=concept_id,
        )
    if row is None:
        return None
    return ContentReportMeResponse(
        id=row.id,
        status=row.status,
        report_target_type=row.report_target_type,
        reported_user_id=row.reported_user_id,
        reason_code=row.reason_code,
        reason_text=row.reason_text,
        created_at=row.created_at,
        has_screenshot=bool(row.image_url),
    )


@router.get("/me/screenshot")
async def get_my_content_report_screenshot(
    report_id: int = Query(..., ge=1, description="Report id (must belong to the current user)"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Serve the screenshot for a report filed by the current user (same file as admin view).
    """
    report = session.get(ContentReport, report_id)
    if (
        report is None
        or report.reported_by_user_id != current_user.id
        or not report.image_url
    ):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Not Found")
    path = resolve_local_asset_path(report.image_url)
    if path is None or not path.is_file():
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Screenshot file not found on server",
        )
    suffix = path.suffix.lower()
    media = (
        "image/jpeg"
        if suffix in (".jpg", ".jpeg")
        else "image/png"
        if suffix == ".png"
        else "application/octet-stream"
    )
    return FileResponse(path, media_type=media, filename=path.name)


@router.post("", response_model=ContentReportCreatedResponse, status_code=status.HTTP_201_CREATED)
async def submit_content_report(
    concept_id: Optional[int] = Form(None),
    report_target_type: str = Form("card"),
    reported_user_id: Optional[int] = Form(None),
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
            report_target_type=report_target_type,
            reported_user_id=reported_user_id,
        )
        return ContentReportCreatedResponse(id=row.id)
    except ValueError as e:
        detail = str(e)
        if detail == ERR_PENDING_REPORT_EXISTS:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=detail,
            ) from e
        msg = detail.lower()
        if "not found" in msg:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=detail,
            ) from e
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=detail,
        ) from e


@router.delete("/me", status_code=status.HTTP_204_NO_CONTENT)
async def cancel_my_content_report(
    report_id: int = Query(..., ge=1, description="Report id"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    try:
        ok = cancel_report_if_new(
            session,
            report_id=report_id,
            reported_by_user_id=current_user.id,
        )
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    if not ok:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found")
    return None
