"""Admin endpoints for moderation content-report queues."""

from fastapi import APIRouter, Depends, HTTPException, Query, status as http_status
from fastapi.responses import FileResponse
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_admin_user
from app.models.content_report import ContentReport
from app.models.models import User
from app.schemas.admin import (
    ConceptsOverTimeResponse,
    ContentReportAdminItem,
    ContentReportDimensionsResponse,
    ContentReportListResponse,
    ContentReportPatchRequest,
    ContentReportPatchResponse,
    DailyCountBucket,
)
from app.services.content_report_service.admin import (
    get_content_reports_over_time,
    list_content_reports_admin,
    list_distinct_reason_codes,
    list_distinct_report_target_types,
    patch_content_report,
    validate_content_report_filters,
)
from app.utils.assets_utils import resolve_local_asset_path

router = APIRouter(prefix="/admin", tags=["admin"])


@router.get("/content-reports/over-time", response_model=ConceptsOverTimeResponse)
async def admin_content_reports_over_time(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    status: list[str] | None = Query(None, description="Repeat for each status; omit = all"),
    reason_code: list[str] | None = Query(None, description="Repeat for each reason; omit = all"),
    priority_min: int | None = Query(None),
    priority_max: int | None = Query(None),
    report_target_type: list[str] | None = Query(None, description="Repeat for each target type; omit = all"),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Daily content report counts (UTC day buckets), with optional filters."""
    try:
        validate_content_report_filters(
            statuses=status,
            reason_codes=reason_code,
            priority_min=priority_min,
            priority_max=priority_max,
            report_target_types=report_target_type,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    try:
        pairs = get_content_reports_over_time(
            session,
            from_s=from_,
            to_s=to,
            statuses=status,
            reason_codes=reason_code,
            priority_min=priority_min,
            priority_max=priority_max,
            report_target_types=report_target_type,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return ConceptsOverTimeResponse(
        buckets=[DailyCountBucket(date=d, count=c) for d, c in pairs]
    )


@router.get("/content-reports/dimensions", response_model=ContentReportDimensionsResponse)
async def admin_content_reports_dimensions(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Reason codes for filter UI (distinct in DB plus allowed submission codes)."""
    codes = list_distinct_reason_codes(session)
    types = list_distinct_report_target_types(session)
    return ContentReportDimensionsResponse(reason_codes=codes, report_target_types=types)


@router.get("/content-reports/{report_id}/screenshot")
async def admin_content_report_screenshot(
    report_id: int,
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """
    Serve the report screenshot from the API filesystem (same path as uploads).
    Use this instead of public GET /assets/... when static files are missing (e.g. ephemeral disk)
    or you need admin-only access. Browser opens via fetch + blob URL with Authorization.
    """
    report = session.get(ContentReport, report_id)
    if report is None or not report.image_url:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail="Not Found")
    path = resolve_local_asset_path(report.image_url)
    if path is None or not path.is_file():
        raise HTTPException(
            status_code=http_status.HTTP_404_NOT_FOUND,
            detail="Screenshot file not found on server (volume / deploy)",
        )
    suffix = path.suffix.lower()
    media = "image/jpeg" if suffix in (".jpg", ".jpeg") else "image/png" if suffix == ".png" else "application/octet-stream"
    return FileResponse(path, media_type=media, filename=path.name)


@router.get("/content-reports", response_model=ContentReportListResponse)
async def admin_content_reports_list(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    status: list[str] | None = Query(None, description="Repeat for each status; omit = all"),
    reason_code: list[str] | None = Query(None, description="Repeat for each reason; omit = all"),
    priority_min: int | None = Query(None),
    priority_max: int | None = Query(None),
    report_target_type: list[str] | None = Query(None, description="Repeat for each target type; omit = all"),
    skip: int = Query(0, ge=0),
    limit: int = Query(50, ge=1, le=200),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Report queue: priority DESC NULLS LAST, then oldest first; optional date and facet filters."""
    try:
        validate_content_report_filters(
            statuses=status,
            reason_codes=reason_code,
            priority_min=priority_min,
            priority_max=priority_max,
            report_target_types=report_target_type,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    try:
        rows, total = list_content_reports_admin(
            session,
            from_s=from_,
            to_s=to,
            statuses=status,
            reason_codes=reason_code,
            priority_min=priority_min,
            priority_max=priority_max,
            report_target_types=report_target_type,
            skip=skip,
            limit=limit,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    items: list[ContentReportAdminItem] = []
    for report, concept_term in rows:
        items.append(
            ContentReportAdminItem(
                id=report.id,
                report_target_type=report.report_target_type,
                reported_user_id=report.reported_user_id,
                concept_id=report.concept_id,
                concept_term=concept_term,
                lemma_source_id=report.lemma_source_id,
                lemma_target_id=report.lemma_target_id,
                reason_code=report.reason_code,
                reason_text=report.reason_text,
                status=report.status,
                priority=report.priority,
                created_at=report.created_at,
                image_url=report.image_url,
                reported_by_user_id=report.reported_by_user_id,
                owned_by_user_id=report.owned_by_user_id,
            )
        )
    return ContentReportListResponse(items=items, total=total)


@router.patch(
    "/content-reports/{report_id}",
    response_model=ContentReportPatchResponse,
)
async def admin_content_reports_patch(
    report_id: int,
    body: ContentReportPatchRequest,
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Update report status and/or priority."""
    try:
        row = patch_content_report(
            session,
            report_id,
            status=body.status,
            priority=body.priority,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    if row is None:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail="Report not found")
    return ContentReportPatchResponse(id=row.id, status=row.status, priority=row.priority)
