"""The admin's Cards tab: concepts, lemmas and cards under one set of filters, and the generate
buttons that run the nightly prefill jobs on what the filters leave to make
(``app/services/admin_cards``, ``admin_cron_run_service``)."""

from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi import status as http_status
from sqlalchemy import func, select
from sqlmodel import Session

from app.core.database import get_session
from app.core.exceptions import InfrastructureError
from app.core.security import get_current_admin_user
from app.models.models import (
    Concept,
    ConceptImage,
    ConceptTopic,
    Language,
    LemmaVersion,
    Topic,
    User,
)
from app.schemas.admin import (
    AdminCronRunListResponse,
    AdminCronRunLogsResponse,
    AdminCronRunResponse,
    AdminCronRunStartRequest,
)
from app.services.admin_cards import levels, tables
from app.services.admin_cards.filters import CardsFilter
from app.services.admin_cron_run_service.service import (
    DuplicateRunError,
    RunNotFoundError,
    get_logs,
    get_run,
    list_runs,
    request_cancel,
    start_run,
)
from app.services.ai_model_service import admin_models, current_model
from app.services.generation_models import (
    MODEL_JOBS,
    choices,
    default_model,
    using_model,
)
from app.services.language_availability_service import get_enabled_language_codes

router = APIRouter(prefix="/admin", tags=["admin"])

Level = Literal["concepts", "lemmas", "cards"]
_LEVEL_JOBS = {"concepts": "vocab_image", "lemmas": "vocab_lemma", "cards": "vocab_breakdown"}


def cards_filter(
    topic_id: list[int] | None = Query(None, description="Concept is on one of these topics"),
    cefr: list[str] | None = Query(None),
    word_type: list[str] | None = Query(None),
    term: str | None = Query(None, description="Substring of the concept's term"),
    language: list[str] | None = Query(None, description="Lemma languages (default: every enabled one)"),
    native: list[str] | None = Query(None, description="Card explanation languages (default: every enabled one)"),
    entry_kind: list[str] | None = Query(None, description="word / sentence"),
    user_languages: bool = Query(False, description="Only languages some user has as native or learning language"),
    model: str | None = Query(None, description="Lemmas and cards: a text model (only its work) or 'missing'; default everything"),
    prompt_status: str = Query(""),
    stale_prompts: bool = Query(False, description="Count the current model's work with outdated or untracked instructions as to make"),
    image_model: str | None = Query(None, description="Concepts: an image model (only its images) or 'missing'; default everything"),
) -> CardsFilter:
    try:
        return CardsFilter.build(
            topic_ids=topic_id, cefr=cefr, word_types=word_type, term=term,
            languages=language, natives=native, entry_kinds=entry_kind,
            user_languages=user_languages, model=model, image_model=image_model, prompt_status=prompt_status,
            stale_prompts=stale_prompts,
        )
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e


@router.get("/cards/dimensions")
def admin_cards_dimensions(
    _admin: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """The sidebar's options: topics (in level order, with their card counts), CEFR levels, word
    types, languages, and the models in use."""
    from app.crons.topic_filter import topic_level_key

    topic_rows = session.exec(
        select(Topic.id, Topic.name, Topic.icon, Topic.visibility, func.count(ConceptTopic.concept_id))
        .join(ConceptTopic, ConceptTopic.topic_id == Topic.id, isouter=True)
        .group_by(Topic.id, Topic.name, Topic.icon, Topic.visibility)
    ).all()
    topics = sorted(
        (
            {"id": tid, "name": name, "icon": icon, "visibility": str(getattr(vis, "value", vis)), "count": int(n)}
            for tid, name, icon, vis, n in topic_rows
        ),
        key=lambda t: (t["visibility"] != "public", topic_level_key(t["name"])),
    )

    def distinct(column) -> list[str]:
        return sorted(str(v) for v in session.exec(select(column).where(column.isnot(None), column != "").distinct()).scalars())

    enabled = get_enabled_language_codes(session)
    languages = [
        {"code": code, "name": name, "enabled": code in enabled}
        for code, name in session.exec(select(Language.code, Language.name).order_by(Language.name)).all()
    ]
    return {
        "topics": topics,
        "cefr_levels": distinct(Concept.cefr),
        "word_types": distinct(Concept.word_type),
        "languages": languages,
        "text_model": current_model("text"),
        "image_model": current_model("image"),
        "text_models": list(dict.fromkeys([*admin_models("text"), *distinct(LemmaVersion.model)])),
        "image_models": list(dict.fromkeys([*admin_models("image"), *distinct(ConceptImage.model)])),
    }


@router.get("/generation-models")
def generation_models(_admin: User = Depends(get_current_admin_user)):
    return {job: {"default": default_model(job), "choices": choices(job)} for job in MODEL_JOBS}


@router.get("/cards/{level}/stats")
def admin_cards_stats(
    level: Level,
    generation_model: str | None = None,
    pack_skip: int = Query(0, ge=0),
    f: CardsFilter = Depends(cards_filter),
    _admin: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """Charts and generate-button candidate counts for one level under the filters. The rows
    per pack come a page of packs at a time, from ``pack_skip``."""
    try:
        with using_model(_LEVEL_JOBS[level], generation_model):
            if level == "concepts":
                return levels.concept_level(session, f)
            if level == "lemmas":
                return levels.lemma_level(session, f, pack_skip)
            return levels.card_level(session, f, pack_skip)
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e


@router.get("/cards/{level}/rows")
def admin_cards_rows(
    level: Level,
    generation_model: str | None = None,
    f: CardsFilter = Depends(cards_filter),
    sort_by: str = Query("id"),
    sort_dir: Literal["asc", "desc"] = Query("asc"),
    state: Literal["current", "older", "missing"] | None = Query(None, description="Cards only"),
    skip: int = Query(0, ge=0),
    limit: int = Query(50, ge=1, le=200),
    _admin: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    """One page of the level's table."""
    try:
        with using_model(_LEVEL_JOBS[level], generation_model):
            if level == "concepts":
                items, total = tables.concept_rows(session, f, sort_by=sort_by, sort_dir=sort_dir, skip=skip, limit=limit)
            elif level == "lemmas":
                items, total = tables.lemma_rows(session, f, sort_by=sort_by, sort_dir=sort_dir, skip=skip, limit=limit)
            else:
                items, total = tables.card_rows(session, f, state=state, sort_dir=sort_dir, skip=skip, limit=limit)
            return {"items": items, "total": total}
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e


@router.post("/cron-runs", response_model=AdminCronRunResponse)
async def admin_cron_run_start(
    body: AdminCronRunStartRequest,
    current_user: User = Depends(get_current_admin_user),
):
    """Start a generate button's run: the first ``max_items`` candidates under the filters."""
    try:
        filters = CardsFilter.build(**body.filters.model_dump())
        row = await start_run(
            job_type=body.job_type,
            generation_model=body.generation_model,
            max_items=body.max_items,
            filters=filters,
            admin_user_id=current_user.id,
        )
    except DuplicateRunError as e:
        raise HTTPException(status_code=http_status.HTTP_409_CONFLICT, detail=str(e)) from e
    except InfrastructureError as e:
        raise HTTPException(status_code=http_status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(e)) from e
    except ValueError as e:
        raise HTTPException(status_code=http_status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
    return AdminCronRunResponse(**row)


@router.get("/cron-runs", response_model=AdminCronRunListResponse)
def admin_cron_runs_list(
    limit: int = Query(10, ge=1, le=50),
    _admin: User = Depends(get_current_admin_user),
):
    return AdminCronRunListResponse(items=[AdminCronRunResponse(**row) for row in list_runs(limit=limit)])


@router.get("/cron-runs/{run_id}", response_model=AdminCronRunResponse)
def admin_cron_run_status(run_id: str, _admin: User = Depends(get_current_admin_user)):
    row = get_run(run_id)
    if row is None:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail="Run not found")
    return AdminCronRunResponse(**row)


@router.get("/cron-runs/{run_id}/logs", response_model=AdminCronRunLogsResponse)
def admin_cron_run_logs(
    run_id: str,
    cursor: int = Query(0, ge=0),
    _admin: User = Depends(get_current_admin_user),
):
    try:
        payload = get_logs(run_id, cursor=cursor)
    except RunNotFoundError as e:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail=str(e)) from e
    return AdminCronRunLogsResponse(**payload)


@router.post("/cron-runs/{run_id}/cancel", response_model=AdminCronRunResponse)
def admin_cron_run_cancel(run_id: str, _admin: User = Depends(get_current_admin_user)):
    try:
        row = request_cancel(run_id)
    except RunNotFoundError as e:
        raise HTTPException(status_code=http_status.HTTP_404_NOT_FOUND, detail=str(e)) from e
    return AdminCronRunResponse(**row)
