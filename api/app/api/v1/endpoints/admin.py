"""
Admin-only endpoints (e.g. trophy award for ad-hoc historical backfill).
"""
import asyncio
from datetime import datetime, timedelta, timezone
from typing import Literal

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from fastapi import status as http_status
from pydantic import BaseModel, Field
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.exceptions import InfrastructureError
from app.core.security import get_current_admin_user
from app.models.models import Language, User
from app.schemas.admin import (
    ConceptAdminRegenerateImageResponse,
    ConceptAdminTopicListResponse,
    ConceptAdminTopicSummary,
    ConceptAdminUpdateRequest,
    ConceptAdminUpdateResponse,
    DailyCountBucket,
    ExerciseDimensionsLanguageRow,
    ExerciseDimensionsResponse,
    ExercisesByHourBucket,
    ExercisesByHourResponse,
    ExercisesOverTimeResponse,
    LanguageCatalogResponse,
    LanguageCatalogRow,
)
from app.services.admin_analytics_service import (
    get_exercise_filter_dimensions,
    get_exercises_by_local_breakdown,
    get_exercises_over_time,
)
from app.services.admin_concept_service import (
    count_concept_lemma_languages,
    fetch_concept_topics_batch,
    list_topics_admin,
    regenerate_concept_image_admin,
    regenerate_concept_lemmas_for_admin,
    update_concept_admin,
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
def award_trophies_for_period_admin(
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


@router.get("/topics", response_model=ConceptAdminTopicListResponse)
def admin_topics_list(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """All topics for the concept edit modal topic picker."""
    rows = list_topics_admin(session)
    return ConceptAdminTopicListResponse(
        items=[ConceptAdminTopicSummary(**row) for row in rows]
    )


@router.patch("/concepts/{concept_id}", response_model=ConceptAdminUpdateResponse)
def admin_update_concept(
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


@router.get("/analytics/exercises-over-time", response_model=ExercisesOverTimeResponse)
def admin_exercises_over_time(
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


@router.get("/languages/catalog", response_model=LanguageCatalogResponse)
def admin_languages_catalog(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """All teaching languages in the catalog (for the languages editor on the admin's Config page)."""
    rows = session.exec(select(Language).order_by(Language.name)).all()
    return LanguageCatalogResponse(
        languages=[
            LanguageCatalogRow(code=lang.code, name=lang.name)
            for lang in rows
        ]
    )


@router.get("/analytics/exercise-dimensions", response_model=ExerciseDimensionsResponse)
def admin_exercise_dimensions(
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
def admin_exercises_by_hour(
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


