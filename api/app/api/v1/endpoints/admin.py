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
    GrammarFeatureLemmaCountRow,
    GrammarFeatureLemmaCountsResponse,
    GrammarFeatureReadTotalRow,
    GrammarFeatureReadTotalsResponse,
    GrammarLemmaDimensionsLanguageRow,
    GrammarLemmaDimensionsResponse,
    GrammarPairOverviewLanguageRow,
    GrammarPairOverviewResponse,
    GrammarPairOverviewRow,
    GuideStates,
    LanguageCatalogResponse,
    LanguageCatalogRow,
)
from app.services.admin_analytics_service import (
    get_exercise_filter_dimensions,
    get_exercises_by_local_breakdown,
    get_exercises_over_time,
    get_grammar_feature_lemma_counts,
    get_grammar_feature_user_grammar_read_seconds,
    get_grammar_lemma_dimensions,
    get_grammar_pair_overview,
)
from app.services.admin_concept_service import (
    count_concept_lemma_languages,
    fetch_concept_topics_batch,
    list_topics_admin,
    regenerate_concept_image_admin,
    regenerate_concept_lemmas_for_admin,
    update_concept_admin,
)
from app.services.ai_model_service import current_model
from app.services.grammar_catalog_service.guide_catalog import (
    catalog_models,
    catalog_queue,
    catalog_state,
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


@router.get("/analytics/grammar-lemma-dimensions", response_model=GrammarLemmaDimensionsResponse)
def admin_grammar_lemma_dimensions(
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Native–learning pairs, CEFR levels, and category keys for Guides tab Grammar chart filters."""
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


@router.get("/analytics/grammar-pair-overview", response_model=GrammarPairOverviewResponse)
def admin_grammar_pair_overview(
    cefr: list[str] | None = Query(
        None,
        description="Repeat to keep only these CEFR rows; omit = all levels",
    ),
    native_language: list[str] | None = Query(
        None,
        description="Repeat per native language code; omit = all",
    ),
    learning_language: list[str] | None = Query(
        None,
        description="Repeat per learning language code; omit = all",
    ),
    model: list[str] | None = Query(
        None,
        description="Repeat per grammar_catalog.model; omit = latest generation",
    ),
    _current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Per native–learning pair and CEFR: users, article reads, lessons, articles, quizzes."""
    rows, cefr_levels, native_langs, learning_langs, models, coverage = get_grammar_pair_overview(
        session,
        cefr=cefr,
        native_languages=native_language,
        learning_languages=learning_language,
        models=model,
    )
    catalogs = catalog_models(session)
    catalogs_to_make = set(catalog_queue(session, older=True))
    # A pair's catalog button sits on one row: its first, the lowest CEFR shown (rows come in CEFR order).
    catalog_row = {}
    for row in rows:
        catalog_row.setdefault(row[0], row[5])
    return GrammarPairOverviewResponse(
        rows=[
            GrammarPairOverviewRow(
                pair_key=pair_key,
                native_language_code=native_code,
                native_language_name=native_name,
                learning_language_code=learning_code,
                learning_language_name=learning_name,
                cefr=cefr_level,
                user_count=user_count,
                read_count=read_count,
                lesson_count=lesson_count,
                article_count=article_count,
                quiz_article_count=quiz_article_count,
                quiz_question_count=quiz_question_count,
                **_guide_coverage(coverage.get((pair_key, cefr_level))),
                catalog_state=catalog_state(pair_key, catalogs),
                catalog_model=catalogs.get(pair_key),
                catalog_to_make=int(pair_key in catalogs_to_make and catalog_row[pair_key] == cefr_level),
            )
            for (
                pair_key,
                native_code,
                native_name,
                learning_code,
                learning_name,
                cefr_level,
                user_count,
                read_count,
                lesson_count,
                article_count,
                quiz_article_count,
                quiz_question_count,
            ) in rows
        ],
        cefr_levels=cefr_levels,
        native_languages=[
            GrammarPairOverviewLanguageRow(language_code=code, language_name=name)
            for code, name in native_langs
        ],
        learning_languages=[
            GrammarPairOverviewLanguageRow(language_code=code, language_name=name)
            for code, name in learning_langs
        ],
        models=models,
        text_model=current_model("text"),
    )


def _guide_coverage(cov) -> dict:
    """A Guides row's lesson and quiz states (none: the row has no catalog rows yet)."""
    if cov is None:
        return {}
    return {
        "lessons": GuideStates(**cov.lessons),
        "quizzes": GuideStates(**cov.quizzes),
        "lessons_to_make": cov.lessons_to_make,
        "quizzes_to_make": cov.quizzes_to_make,
    }


@router.get("/analytics/grammar-feature-lemma-counts", response_model=GrammarFeatureLemmaCountsResponse)
def admin_grammar_feature_lemma_counts(
    language: list[str] | None = Query(
        None,
        description="Repeat per selected native–learning pair stem (e.g. en-it); omit = all",
    ),
    is_primary: bool = Query(
        False,
        description="If true, count only grammar_tag rows with is_primary",
    ),
    cefr: list[str] | None = Query(
        None,
        description="Repeat to filter by grammar_catalog.cefr; omit = all",
    ),
    category: str | None = Query(
        None,
        description="First segment of feature name before '.'; omit = all",
    ),
    model: list[str] | None = Query(
        None,
        description="Repeat per grammar_catalog.model; omit = latest generation",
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
        models=model,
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
def admin_grammar_feature_read_stats(
    language: list[str] | None = Query(
        None,
        description="Repeat per selected native–learning pair stem (e.g. en-it); omit = all",
    ),
    cefr: list[str] | None = Query(
        None,
        description="Repeat to filter by grammar_catalog.cefr; omit = all",
    ),
    category: str | None = Query(
        None,
        description="First segment of feature name before '.'; omit = all",
    ),
    model: list[str] | None = Query(
        None,
        description="Repeat per grammar_catalog.model; omit = latest generation",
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
        models=model,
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


