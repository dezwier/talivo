"""
Admin-only endpoints (e.g. trophy award for ad-hoc historical backfill).
"""
from datetime import datetime, timezone, timedelta
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, status as http_status
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_admin_user
from app.models.content_report import ContentReport
from app.models.models import User
from app.utils.assets_utils import resolve_local_asset_path
from app.schemas.admin import (
    ConceptsOverTimeResponse,
    ExercisesOverTimeResponse,
    ContentReportAdminItem,
    ContentReportListResponse,
    ContentReportPatchRequest,
    ContentReportPatchResponse,
    ContentReportStatsResponse,
    ContentReportStatusCount,
    DailyCountBucket,
    ExerciseDimensionsLanguageRow,
    ExerciseDimensionsResponse,
    ExercisesByHourBucket,
    ExercisesByHourResponse,
    LanguageCountRow,
    LemmasByLanguageResponse,
    UserDimensionsResponse,
    UsersOverTimeResponse,
)
from app.services.admin_analytics_service import (
    get_concepts_over_time,
    get_exercise_filter_dimensions,
    get_exercises_by_local_breakdown,
    get_exercises_over_time,
    get_lemmas_by_language,
    get_user_filter_dimensions,
    get_users_over_time,
)
from app.services.content_report_admin_service import (
    ALLOWED_REPORT_STATUSES,
    content_report_stats,
    list_content_reports_admin,
    patch_content_report,
)
from app.services.user_service import award_trophies_for_period

router = APIRouter(prefix="/admin", tags=["admin"])


class TrophyAwardRequest(BaseModel):
    """Request to award trophies for a specific period (ad-hoc historical)."""
    period_type: str = Field(..., description="week | month | year")
    period_start: str = Field(..., description="Period start date as YYYY-MM-DD (week: Monday on or before; month: 1st; year: Jan 1)")


class TrophyAwardResponse(BaseModel):
    """Response after awarding trophies."""
    trophies_written: int = Field(..., description="Number of trophy rows written (insert or update)")


def _parse_period_start(period_type: str, period_start_str: str) -> datetime:
    """Parse period_start string and return UTC datetime for the period start."""
    try:
        parsed = datetime.strptime(period_start_str.strip()[:10], "%Y-%m-%d")
        d = parsed.date()
    except ValueError as exc:
        raise HTTPException(status_code=400, detail="period_start must be YYYY-MM-DD") from exc
    if period_type == "week":
        days_since_monday = d.weekday()
        monday = d - timedelta(days=days_since_monday)
        return datetime(monday.year, monday.month, monday.day, 0, 0, 0, tzinfo=timezone.utc)
    if period_type == "month":
        return datetime(d.year, d.month, 1, 0, 0, 0, tzinfo=timezone.utc)
    if period_type == "year":
        return datetime(d.year, 1, 1, 0, 0, 0, tzinfo=timezone.utc)
    raise HTTPException(status_code=400, detail="period_type must be week, month, or year")


@router.post("/trophies/award", response_model=TrophyAwardResponse)
async def award_trophies_for_period_admin(
    request: TrophyAwardRequest,
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """
    Award trophies for a specific past period (ad-hoc historical backfill).
    Admin only. Idempotent: safe to run multiple times for the same period.
    """
    period_start = _parse_period_start(request.period_type, request.period_start)
    written = award_trophies_for_period(session, request.period_type, period_start)
    return TrophyAwardResponse(trophies_written=written)


@router.get("/analytics/concepts-over-time", response_model=ConceptsOverTimeResponse)
async def admin_concepts_over_time(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Daily concept creation counts (dashboard line chart: Cards)."""
    try:
        pairs = get_concepts_over_time(session, from_s=from_, to_s=to)
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return ConceptsOverTimeResponse(
        buckets=[DailyCountBucket(date=d, count=c) for d, c in pairs]
    )


@router.get("/analytics/exercises-over-time", response_model=ExercisesOverTimeResponse)
async def admin_exercises_over_time(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    exercise_type: list[str] | None = Query(
        None,
        description="Repeat for each selected type; omit = all types",
    ),
    language: list[str] | None = Query(
        None,
        description="Target language code(s); omit = all languages",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Daily exercise completion counts (dashboard line chart: Learn)."""
    try:
        pairs = get_exercises_over_time(
            session,
            from_s=from_,
            to_s=to,
            exercise_types=exercise_type,
            languages=language,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return ExercisesOverTimeResponse(
        buckets=[DailyCountBucket(date=d, count=c) for d, c in pairs]
    )


@router.get("/analytics/users-over-time", response_model=UsersOverTimeResponse)
async def admin_users_over_time(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    native_language: list[str] | None = Query(
        None,
        description="Native language code(s); omit = all",
    ),
    learning_language: list[str] | None = Query(
        None,
        description="Learning language code(s); omit = all",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Daily new user counts (dashboard line chart: User)."""
    try:
        pairs = get_users_over_time(
            session,
            from_s=from_,
            to_s=to,
            native_languages=native_language,
            learning_languages=learning_language,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return UsersOverTimeResponse(
        buckets=[DailyCountBucket(date=d, count=c) for d, c in pairs]
    )


@router.get("/analytics/user-dimensions", response_model=UserDimensionsResponse)
async def admin_user_dimensions(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Distinct native and learning languages on users (User tab filters)."""
    native_pairs, learning_pairs = get_user_filter_dimensions(session)
    return UserDimensionsResponse(
        native_languages=[
            ExerciseDimensionsLanguageRow(language_code=code, language_name=name)
            for code, name in native_pairs
        ],
        learning_languages=[
            ExerciseDimensionsLanguageRow(language_code=code, language_name=name)
            for code, name in learning_pairs
        ],
    )


@router.get("/analytics/lemmas-by-language", response_model=LemmasByLanguageResponse)
async def admin_lemmas_by_language(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Lemma counts per language code (bar chart)."""
    rows = get_lemmas_by_language(session)
    return LemmasByLanguageResponse(
        rows=[
            LanguageCountRow(language_code=code, language_name=name, count=c)
            for code, name, c in rows
        ]
    )


@router.get("/analytics/exercise-dimensions", response_model=ExerciseDimensionsResponse)
async def admin_exercise_dimensions(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Distinct exercise types and target languages (Learn tab chart filters)."""
    exercise_types, lang_pairs = get_exercise_filter_dimensions(session)
    return ExerciseDimensionsResponse(
        exercise_types=exercise_types,
        languages=[
            ExerciseDimensionsLanguageRow(language_code=code, language_name=name)
            for code, name in lang_pairs
        ],
    )


@router.get("/analytics/exercises-by-hour", response_model=ExercisesByHourResponse)
async def admin_exercises_by_hour(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    breakdown: Literal["time_of_day", "weekday", "day_of_month", "day_of_year"] = Query(
        "time_of_day",
        description="Bucket exercises in each user's local wall time",
    ),
    granularity: Literal["hour", "half_hour"] = Query(
        "hour",
        description="Only used when breakdown is time_of_day",
    ),
    exercise_type: list[str] | None = Query(
        None,
        description="Repeat for each selected type; omit = all types",
    ),
    language: list[str] | None = Query(
        None,
        description="Target language code(s); omit = all languages",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Exercises per local time-of-day, weekday, day-of-month, or day-of-year (stacked success / hint / fail)."""
    try:
        bd, gran_out, slot_count, dense = get_exercises_by_local_breakdown(
            session,
            from_s=from_,
            to_s=to,
            breakdown=breakdown,
            granularity=granularity,
            exercise_types=exercise_type,
            languages=language,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return ExercisesByHourResponse(
        breakdown=bd,
        granularity=gran_out,
        slot_count=slot_count,
        buckets=[
            ExercisesByHourBucket(slot=s, success_count=su, hint_count=hi, fail_count=fa)
            for s, su, hi, fa in dense
        ],
    )


@router.get("/content-reports/stats", response_model=ContentReportStatsResponse)
async def admin_content_reports_stats(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Counts of content reports by status."""
    rows = content_report_stats(session)
    return ContentReportStatsResponse(
        by_status=[ContentReportStatusCount(status=s, count=c) for s, c in rows]
    )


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
    status_filter: str | None = Query(None, alias="status", description="Filter by status"),
    skip: int = Query(0, ge=0),
    limit: int = Query(50, ge=1, le=200),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Moderation queue: priority DESC NULLS LAST, then oldest first."""
    if status_filter is not None and status_filter not in ALLOWED_REPORT_STATUSES:
        raise HTTPException(
            status_code=http_status.HTTP_400_BAD_REQUEST,
            detail=f"status must be one of: {sorted(ALLOWED_REPORT_STATUSES)}",
        )
    rows, total = list_content_reports_admin(
        session, status_filter=status_filter, skip=skip, limit=limit
    )
    items: list[ContentReportAdminItem] = []
    for report, concept_term in rows:
        items.append(
            ContentReportAdminItem(
                id=report.id,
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
