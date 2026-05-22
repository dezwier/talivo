"""
Admin-only endpoints (e.g. trophy award for ad-hoc historical backfill).
"""
import asyncio
from datetime import datetime, timezone, timedelta
from typing import Literal

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, Request, status as http_status
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_admin_user
from app.models.content_report import ContentReport
from app.models.models import User
from app.utils.assets_utils import resolve_local_asset_path
from app.core.exceptions import InfrastructureError
from app.schemas.admin import (
    ConceptAdminDimensionsResponse,
    ConceptAdminLemmaSummary,
    ConceptAdminListItem,
    ConceptAdminListResponse,
    ConceptAdminRegenerateImageResponse,
    ConceptAdminTopicListResponse,
    ConceptAdminTopicSummary,
    ConceptAdminUpdateRequest,
    ConceptAdminUpdateResponse,
    AdminCronRunListResponse,
    AdminCronRunLogsResponse,
    AdminCronRunResponse,
    AdminCronRunStartRequest,
    ConceptsOverTimeResponse,
    EntryKindCountRow,
    EntryKindDistributionResponse,
    ExercisesOverTimeResponse,
    ContentReportAdminItem,
    ContentReportDimensionsResponse,
    ContentReportListResponse,
    ContentReportPatchRequest,
    ContentReportPatchResponse,
    DailyCountBucket,
    ExerciseDimensionsLanguageRow,
    ExerciseDimensionsResponse,
    ExercisesByHourBucket,
    ExercisesByHourResponse,
    GrammarFeatureLemmaCountRow,
    GrammarFeatureLemmaCountsResponse,
    GrammarFeatureReadTotalRow,
    GrammarFeatureReadTotalsResponse,
    GrammarLemmaDimensionsLanguageRow,
    GrammarLemmaDimensionsResponse,
    LanguageCountRow,
    LemmasByLanguageResponse,
    UserAdminListItem,
    UserAdminListResponse,
    UserAdminUpdateRequest,
    UserDimensionsResponse,
    UsersOverTimeResponse,
)
from app.services.admin_analytics_service import (
    get_concepts_over_time,
    get_entry_kind_distribution,
    get_exercise_filter_dimensions,
    get_exercises_by_local_breakdown,
    get_exercises_over_time,
    get_grammar_feature_lemma_counts,
    get_grammar_feature_user_grammar_read_seconds,
    get_grammar_lemma_dimensions,
    get_lemmas_by_language,
    get_user_filter_dimensions,
    get_users_over_time,
)
from app.services.admin_concept_service import (
    fetch_concept_lemma_summaries,
    fetch_concept_topics_batch,
    get_concept_filter_dimensions,
    list_concepts_admin,
    list_topics_admin,
    regenerate_concept_image_admin,
    regenerate_concept_lemmas_for_admin,
    count_concept_lemma_languages,
    update_concept_admin,
    validate_concept_list_filters,
)
from app.services.admin_cron_run_service import (
    AdminCronFilterParams,
    DuplicateRunError,
    RunNotFoundError,
    get_logs as get_admin_cron_run_logs,
    get_run as get_admin_cron_run,
    list_runs as list_admin_cron_runs,
    request_cancel as request_admin_cron_run_cancel,
    start_run as start_admin_cron_run,
)
from app.services.content_report_admin_service import (
    get_content_reports_over_time,
    list_content_reports_admin,
    list_distinct_reason_codes,
    list_distinct_report_target_types,
    patch_content_report,
    validate_content_report_filters,
)
from app.services.image_service import get_concept_image_url
from app.services.admin_user_service import (
    list_users_admin,
    update_user_admin,
    validate_user_list_filters,
)
from app.services.subscription_service import get_subscriber_user_ids
from app.services.user_service import award_trophies_for_period, delete_user_account

router = APIRouter(prefix="/admin", tags=["admin"])


def _admin_cron_run_response(row: dict) -> AdminCronRunResponse:
    return AdminCronRunResponse(
        id=row["id"],
        job_type=row["job_type"],
        status=row["status"],
        max_items=row["max_items"],
        matched_concept_count=row.get("matched_concept_count", 0),
        admin_user_id=row["admin_user_id"],
        exit_code=row.get("exit_code"),
        stats=row.get("stats"),
        cancel_requested=bool(row.get("cancel_requested")),
        started_at=row["started_at"],
        finished_at=row.get("finished_at"),
    )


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


@router.get("/concepts/dimensions", response_model=ConceptAdminDimensionsResponse)
async def admin_concepts_dimensions(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Distinct cefr and word_type values for Cards tab concept table filters."""
    cefr_levels, word_types = get_concept_filter_dimensions(session)
    return ConceptAdminDimensionsResponse(cefr_levels=cefr_levels, word_types=word_types)


@router.get("/concepts", response_model=ConceptAdminListResponse)
async def admin_concepts_list(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    entry_kind: list[Literal["word", "phrase", "sentence"]] | None = Query(
        None,
        description="Repeat for each selected entry kind; omit = all kinds",
    ),
    cefr: list[str] | None = Query(None, description="Repeat for each CEFR level; omit = all"),
    word_type: list[str] | None = Query(None, description="Repeat for each word_type; omit = all"),
    language: list[str] | None = Query(
        None,
        description="Lemma language code(s); concept must have ≥1 lemma in a selected language",
    ),
    user_id: int | None = Query(None, description="Filter by concept.user_id"),
    term_contains: str | None = Query(
        None,
        description="Case-insensitive substring match on concept.term",
    ),
    description_contains: str | None = Query(
        None,
        description="Case-insensitive substring match on concept.description",
    ),
    topic_id: list[int] | None = Query(
        None,
        description="Repeat for each topic id; concept must belong to ≥1 selected topic",
    ),
    has_image: list[int] | None = Query(
        None,
        description="Repeat with 1 (has image) and/or 0 (no image); omit or both = all",
    ),
    topic_visibility: list[Literal["public", "private"]] | None = Query(
        None,
        description="Repeat for each visibility; concept must belong to ≥1 matching topic",
    ),
    sort_by: str = Query("created_at", description="Column to sort by"),
    sort_dir: Literal["asc", "desc"] = Query("desc", description="Sort direction"),
    skip: int = Query(0, ge=0),
    limit: int = Query(50, ge=1, le=200),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Paginated concept list with all concept columns (Cards tab table)."""
    try:
        validate_concept_list_filters(
            entry_kinds=entry_kind,
            sort_by=sort_by,
            sort_dir=sort_dir,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    try:
        rows, total = list_concepts_admin(
            session,
            from_s=from_,
            to_s=to,
            entry_kinds=entry_kind,
            cefr_levels=cefr,
            word_types=word_type,
            language_codes=language,
            user_id=user_id,
            term_contains=term_contains,
            description_contains=description_contains,
            topic_ids=topic_id,
            has_image=has_image,
            topic_visibility=topic_visibility,
            sort_by=sort_by,
            sort_dir=sort_dir,
            skip=skip,
            limit=limit,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    concept_ids = [concept.id for concept, _ in rows if concept.id is not None]
    lemmas_by_concept = fetch_concept_lemma_summaries(session, concept_ids)
    topics_by_concept = fetch_concept_topics_batch(session, concept_ids)
    items = [
        ConceptAdminListItem(
            id=concept.id,
            user_id=concept.user_id,
            updated_by_user_id=concept.updated_by_user_id,
            term=concept.term,
            description=concept.description,
            cefr=concept.cefr,
            example_sentence=concept.example_sentence,
            word_type=concept.word_type,
            attribution=concept.attribution,
            photo_created_at=concept.photo_created_at,
            created_at=concept.created_at,
            updated_at=concept.updated_at,
            lemma_count=lemma_count,
            lemmas=[
                ConceptAdminLemmaSummary(**row)
                for row in lemmas_by_concept.get(concept.id, [])
            ],
            image_url=get_concept_image_url(concept.id),
            topics=[
                ConceptAdminTopicSummary(**row)
                for row in topics_by_concept.get(concept.id, [])
            ],
        )
        for concept, lemma_count in rows
    ]
    return ConceptAdminListResponse(items=items, total=total)


@router.get("/topics", response_model=ConceptAdminTopicListResponse)
async def admin_topics_list(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """All topics for the concept edit modal topic picker."""
    rows = list_topics_admin(session)
    return ConceptAdminTopicListResponse(
        items=[ConceptAdminTopicSummary(**row) for row in rows]
    )


@router.patch("/concepts/{concept_id}", response_model=ConceptAdminUpdateResponse)
async def admin_update_concept(
    concept_id: int,
    body: ConceptAdminUpdateRequest,
    background_tasks: BackgroundTasks,
    current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Update concept lexicon fields.

    Regenerates lemmas in the background only when term, description, or example
    sentence change. Topics, CEFR, word type, and attribution updates do not.
    """
    try:
        concept, should_regenerate = update_concept_admin(
            session,
            concept_id=concept_id,
            admin_user_id=current_user.id,
            term=body.term,
            description=body.description,
            example_sentence=body.example_sentence,
            cefr=body.cefr,
            word_type=body.word_type,
            attribution=body.attribution,
            topic_ids=body.topic_ids,
        )
    except ValueError as e:
        msg = str(e)
        if "not found" in msg.lower():
            raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail=msg) from e
        if "cannot update" in msg.lower():
            raise HTTPException(status_code=http_status.HTTP_403_FORBIDDEN, detail=msg) from e
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=msg) from e

    languages_regenerated = 0
    if should_regenerate:
        languages_regenerated = count_concept_lemma_languages(session, concept_id)
        if languages_regenerated > 0:
            background_tasks.add_task(regenerate_concept_lemmas_for_admin, concept_id)

    topics = fetch_concept_topics_batch(session, [concept_id]).get(concept_id, [])

    return ConceptAdminUpdateResponse(
        id=concept.id,
        term=concept.term,
        description=concept.description,
        example_sentence=concept.example_sentence,
        cefr=concept.cefr,
        word_type=concept.word_type,
        attribution=concept.attribution,
        topics=[ConceptAdminTopicSummary(**row) for row in topics],
        lemmas_regenerated=languages_regenerated > 0,
        languages_regenerated=languages_regenerated,
    )


@router.post(
    "/concepts/{concept_id}/regenerate-image",
    response_model=ConceptAdminRegenerateImageResponse,
)
async def admin_regenerate_concept_image(
    concept_id: int,
    _current_user: User = Depends(get_current_admin_user),
):
    """Generate and store a new AI image for a concept (same logic as app regenerate)."""
    try:
        image_url = await asyncio.to_thread(regenerate_concept_image_admin, concept_id)
    except ValueError as e:
        msg = str(e)
        if "not found" in msg.lower():
            raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail=msg) from e
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=msg) from e
    except InfrastructureError as e:
        raise HTTPException(
            status_code=http_status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=str(e),
        ) from e
    return ConceptAdminRegenerateImageResponse(
        id=concept_id,
        image_url=image_url,
    )


@router.post("/cron-runs", response_model=AdminCronRunResponse)
async def admin_cron_run_start(
    body: AdminCronRunStartRequest,
    request: Request,
    current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Start a manual prefill job using the current concepts-table filter set."""
    filters = AdminCronFilterParams(
        from_s=body.from_,
        to_s=body.to,
        entry_kinds=body.entry_kind,
        cefr_levels=body.cefr,
        word_types=body.word_type,
        language_codes=body.language,
        user_id=body.user_id,
        term_contains=body.term_contains,
        description_contains=body.description_contains,
        topic_ids=body.topic_id,
        has_image=body.has_image,
        topic_visibility=body.topic_visibility,
        prefill_languages=body.prefill_languages,
    )
    try:
        row = await start_admin_cron_run(
            session,
            arq_redis=request.app.state.arq_redis,
            job_type=body.job_type,
            max_items=body.max_items,
            filters=filters,
            admin_user_id=current_user.id,
        )
    except DuplicateRunError as e:
        raise HTTPException(
            status_code=http_status.HTTP_409_CONFLICT,
            detail=str(e),
        ) from e
    except InfrastructureError as e:
        raise HTTPException(
            status_code=http_status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(e),
        ) from e
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return _admin_cron_run_response(row)


@router.get("/cron-runs", response_model=AdminCronRunListResponse)
async def admin_cron_runs_list(
    limit: int = Query(10, ge=1, le=50),
    _current_user: User = Depends(get_current_admin_user),
):
    rows = list_admin_cron_runs(limit=limit)
    return AdminCronRunListResponse(items=[_admin_cron_run_response(row) for row in rows])


@router.get("/cron-runs/{run_id}", response_model=AdminCronRunResponse)
async def admin_cron_run_status(
    run_id: str,
    _current_user: User = Depends(get_current_admin_user),
):
    row = get_admin_cron_run(run_id)
    if row is None:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail="Run not found")
    return _admin_cron_run_response(row)


@router.get("/cron-runs/{run_id}/logs", response_model=AdminCronRunLogsResponse)
async def admin_cron_run_logs(
    run_id: str,
    cursor: int = Query(0, ge=0),
    _current_user: User = Depends(get_current_admin_user),
):
    try:
        payload = get_admin_cron_run_logs(run_id, cursor=cursor)
    except RunNotFoundError as e:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail=str(e)) from e
    return AdminCronRunLogsResponse(**payload)


@router.post("/cron-runs/{run_id}/cancel", response_model=AdminCronRunResponse)
async def admin_cron_run_cancel(
    run_id: str,
    _current_user: User = Depends(get_current_admin_user),
):
    try:
        row = request_admin_cron_run_cancel(run_id)
    except RunNotFoundError as e:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail=str(e)) from e
    return _admin_cron_run_response(row)


@router.get("/analytics/concepts-over-time", response_model=ConceptsOverTimeResponse)
async def admin_concepts_over_time(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    scope: Literal["card", "lemma"] = Query("card", description="Aggregation level: card (concept) or lemma"),
    entry_kind: list[Literal["word", "phrase", "sentence"]] | None = Query(
        None,
        description="Repeat for each selected entry kind; omit = all kinds",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Daily concept creation counts (dashboard line chart: Cards)."""
    try:
        pairs = get_concepts_over_time(
            session,
            from_s=from_,
            to_s=to,
            entry_kinds=entry_kind,
            scope=scope,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return ConceptsOverTimeResponse(
        buckets=[DailyCountBucket(date=d, count=c) for d, c in pairs]
    )


@router.get("/analytics/entry-kind-distribution", response_model=EntryKindDistributionResponse)
async def admin_entry_kind_distribution(
    from_: str | None = Query(None, alias="from", description="Start date YYYY-MM-DD (inclusive)"),
    to: str | None = Query(None, description="End date YYYY-MM-DD (inclusive)"),
    scope: Literal["card", "lemma"] = Query("card", description="Aggregation level: card (concept) or lemma"),
    entry_kind: list[Literal["word", "phrase", "sentence"]] | None = Query(
        None,
        description="Repeat for each selected entry kind; omit = all kinds",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Distribution by lemma entry kind (lemma scope) or concept word type (card scope)."""
    try:
        rows = get_entry_kind_distribution(
            session,
            from_s=from_,
            to_s=to,
            entry_kinds=entry_kind,
            scope=scope,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return EntryKindDistributionResponse(
        rows=[
            EntryKindCountRow(entry_kind=kind, count=count)
            for kind, count in rows
        ]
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


@router.get("/users", response_model=UserAdminListResponse)
async def admin_users_list(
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
    search: str | None = Query(
        None,
        description="Case-insensitive match on username, email, or full name",
    ),
    sort_by: str = Query("created_at", description="Column to sort by"),
    sort_dir: Literal["asc", "desc"] = Query("desc", description="Sort direction"),
    skip: int = Query(0, ge=0),
    limit: int = Query(50, ge=1, le=200),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Paginated user list for the admin User tab table."""
    try:
        validate_user_list_filters(sort_by=sort_by, sort_dir=sort_dir)
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    try:
        rows, total = list_users_admin(
            session,
            from_s=from_,
            to_s=to,
            native_languages=native_language,
            learning_languages=learning_language,
            search=search,
            sort_by=sort_by,
            sort_dir=sort_dir,
            skip=skip,
            limit=limit,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    user_ids = [u.id for u in rows if u.id is not None]
    subscriber_ids = get_subscriber_user_ids(session, user_ids)
    items = [
        UserAdminListItem(
            id=user.id,
            username=user.username,
            email=user.email,
            full_name=user.full_name,
            lang_native=user.lang_native,
            lang_learning=user.lang_learning,
            created_at=user.created_at,
            is_admin=user.is_admin,
            is_subscriber=user.id in subscriber_ids,
            timezone=user.timezone,
            trophy_write_count=user.trophy_write_count,
            trophy_learn_count=user.trophy_learn_count,
            trophy_graduate_count=user.trophy_graduate_count,
            daily_goal=user.daily_goal,
        )
        for user in rows
    ]
    return UserAdminListResponse(items=items, total=total)


def _user_admin_list_item(session: Session, user: User) -> UserAdminListItem:
    subscriber_ids = get_subscriber_user_ids(session, [user.id])
    return UserAdminListItem(
        id=user.id,
        username=user.username,
        email=user.email,
        full_name=user.full_name,
        lang_native=user.lang_native,
        lang_learning=user.lang_learning,
        created_at=user.created_at,
        is_admin=user.is_admin,
        is_subscriber=user.id in subscriber_ids,
        timezone=user.timezone,
        trophy_write_count=user.trophy_write_count,
        trophy_learn_count=user.trophy_learn_count,
        trophy_graduate_count=user.trophy_graduate_count,
        daily_goal=user.daily_goal,
    )


@router.patch("/users/{user_id}", response_model=UserAdminListItem)
async def admin_update_user(
    user_id: int,
    body: UserAdminUpdateRequest,
    current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Update profile fields for a user (admin User tab edit dialog)."""
    try:
        user = update_user_admin(
            session,
            user_id=user_id,
            acting_admin_id=current_user.id,
            username=body.username,
            email=str(body.email) if body.email is not None else None,
            full_name=body.full_name,
            lang_native=body.lang_native,
            lang_learning=body.lang_learning,
            is_admin=body.is_admin,
            is_subscriber=body.is_subscriber,
        )
        session.commit()
        session.refresh(user)
    except ValueError as error:
        detail = str(error)
        status = (
            http_status.HTTP_404_NOT_FOUND
            if detail == "User not found"
            else http_status.HTTP_400_BAD_REQUEST
        )
        raise HTTPException(status_code=status, detail=detail) from error
    return _user_admin_list_item(session, user)


@router.delete("/users/{user_id}", status_code=http_status.HTTP_204_NO_CONTENT)
async def admin_delete_user(
    user_id: int,
    current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Permanently delete a user (same data removal as app account delete)."""
    if user_id == current_user.id:
        raise HTTPException(
            status_code=http_status.HTTP_400_BAD_REQUEST,
            detail="Cannot delete your own admin account",
        )
    try:
        delete_user_account(session, user_id)
        return None
    except ValueError as error:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    except Exception as error:
        raise HTTPException(
            status_code=http_status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete user: {str(error)}",
        ) from error


@router.get("/analytics/lemmas-by-language", response_model=LemmasByLanguageResponse)
async def admin_lemmas_by_language(
    scope: Literal["card", "lemma"] = Query("card", description="Aggregation level: card (concept) or lemma"),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Lemma counts per language code (bar chart)."""
    rows = get_lemmas_by_language(session, scope=scope)
    return LemmasByLanguageResponse(
        rows=[
            LanguageCountRow(language_code=code, language_name=name, count=c)
            for code, name, c in rows
        ]
    )


@router.get("/analytics/grammar-lemma-dimensions", response_model=GrammarLemmaDimensionsResponse)
async def admin_grammar_lemma_dimensions(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Learning languages, CEFR levels, and category keys for Learn tab Grammar chart filters."""
    langs, cefr_levels, categories = get_grammar_lemma_dimensions(session)
    return GrammarLemmaDimensionsResponse(
        languages=[
            GrammarLemmaDimensionsLanguageRow(
                language_code=code,
                language_name=name,
                tagged_lemma_count=cnt,
            )
            for code, name, cnt in langs
        ],
        cefr_levels=cefr_levels,
        categories=categories,
    )


@router.get("/analytics/grammar-feature-lemma-counts", response_model=GrammarFeatureLemmaCountsResponse)
async def admin_grammar_feature_lemma_counts(
    language: list[str] | None = Query(
        None,
        description="Repeat per selected learning language; omit = all",
    ),
    is_primary: bool = Query(
        False,
        description="If true, count only grammar_tag rows with is_primary",
    ),
    cefr: str | None = Query(None, description="Filter by grammar_catalog.cefr; omit = all"),
    category: str | None = Query(
        None,
        description="First segment of feature name before '.'; omit = all",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Per grammar catalog feature: distinct tagged lemma count (admin global, non-empty term)."""
    rows = get_grammar_feature_lemma_counts(
        session,
        languages=language,
        primary_only=is_primary,
        cefr=cefr,
        category=category,
    )
    return GrammarFeatureLemmaCountsResponse(
        rows=[
            GrammarFeatureLemmaCountRow(
                grammar_catalog_id=gid,
                feature_name=nm,
                lemma_count=lc,
                cefr=cefr_v,
                step=step_v,
                category_key=cat_k,
            )
            for gid, nm, lc, cefr_v, step_v, cat_k in rows
        ]
    )


@router.get("/analytics/grammar-feature-read-stats", response_model=GrammarFeatureReadTotalsResponse)
async def admin_grammar_feature_read_stats(
    language: list[str] | None = Query(
        None,
        description="Repeat per selected learning language; omit = all",
    ),
    cefr: str | None = Query(None, description="Filter by grammar_catalog.cefr; omit = all"),
    category: str | None = Query(
        None,
        description="First segment of feature name before '.'; omit = all",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Per grammar catalog feature: read totals, readers, and favorite counts (all time)."""
    rows = get_grammar_feature_user_grammar_read_seconds(
        session,
        languages=language,
        cefr=cefr,
        category=category,
    )
    return GrammarFeatureReadTotalsResponse(
        rows=[
            GrammarFeatureReadTotalRow(
                grammar_catalog_id=gid,
                total_read_seconds=sec,
                reader_count=readers,
                favorite_count=favs,
            )
            for gid, sec, readers, favs in rows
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
