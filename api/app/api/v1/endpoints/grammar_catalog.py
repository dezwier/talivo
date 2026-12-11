"""
Grammar catalog endpoints for listing grammar features and fetching localized articles.

This is used by the Learn tab Grammar catalog UI.
"""

import logging

from fastapi import APIRouter, BackgroundTasks, Body, Depends, HTTPException, Query, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_admin_user, get_current_user, get_current_user_optional
from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.models.models import User
from app.schemas.grammar_catalog import (
    GrammarArticleFavoriteBody,
    GrammarArticleReadBody,
    GrammarArticleResponse,
    GrammarCatalogListResponse,
    GrammarCatalogOnboardBody,
    GrammarCoursePracticeSessionBody,
    GrammarPracticeSessionResponse,
    GrammarQuestionAnswerBody,
    GrammarQuestionAnswerResponse,
    GrammarQuestionFeedbackBody,
    GrammarQuestionFeedbackResponse,
    GrammarReadingProgressResponse,
    GrammarReadingSessionBody,
    GrammarTaggedLemmasResponse,
)
from app.services import job_queue as jq
from app.services.ai_model_service import user_model_order
from app.services.grammar_catalog_service import (
    build_grammar_catalog_list_response,
    build_tagged_lemmas_response,
)
from app.services.grammar_catalog_service.article_generate import (
    ArticleGenerationError,
    regenerate_article_preserving_quiz,
)
from app.services.grammar_catalog_service.article_versions import (
    pick_article,
    set_model,
    versions_of,
)
from app.services.grammar_catalog_service.catalog_version import (
    article_source_for_catalog,
    onboard_user_catalog,
)
from app.services.grammar_catalog_service.helpers import (
    feature_article_description,
    feature_article_title,
)
from app.services.grammar_catalog_service.practice_quiz import (
    generate_and_append_practice_questions,
    start_course_practice_session,
    start_practice_session,
)
from app.services.grammar_catalog_service.quiz import (
    MAX_PRACTICE_QUESTIONS_PER_ARTICLE,
    assemble_quiz_for_catalog,
    count_practice_questions,
)
from app.services.lemma_service.service import validate_language_codes
from app.services.user_grammar_service import (
    article_read_from_row,
    reading_start,
    reading_stop,
    record_question_answer,
    set_article_read,
    set_favorite,
    set_question_feedback,
    user_grammar_map_for_catalogs,
)

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/grammar-catalog", tags=["grammar-catalog"])


async def _enqueue_practice_top_up(
    catalog_id: int | None,
    background_tasks: BackgroundTasks,
    model: str | None = None,
) -> None:
    cid = int(catalog_id or 0)
    if cid <= 0:
        return
    try:
        await jq.enqueue_grammar_practice_quiz_job(cid, model)
    except Exception:
        logger.exception(
            "Failed to enqueue grammar practice quiz catalog_id=%s",
            cid,
        )
        background_tasks.add_task(generate_and_append_practice_questions, cid, model)


@router.get("", response_model=GrammarCatalogListResponse)
def get_grammar_catalog_features(
    learning_language_code: str = Query(
        ...,
        min_length=2,
        max_length=8,
        description="Learning language code (matches grammar_catalog.learning_language_code)",
    ),
    native_language_code: str = Query(
        ...,
        min_length=2,
        max_length=8,
        description="Native language code (matches grammar_catalog.native_language_code)",
    ),
    current_user: User | None = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """
    List grammar catalog features for the requested native–learning pair.

    Returns features sorted by `step` (YAML order), with null steps ordered last.
    """
    code = learning_language_code.strip().lower()
    native_code = native_language_code.strip().lower()
    validate_language_codes(session, [code, native_code])

    user_id = int(current_user.id) if current_user is not None and current_user.id is not None else None
    response = build_grammar_catalog_list_response(
        session,
        learning_language_code=code,
        native_language_code=native_code,
        user_id=user_id,
    )
    if user_id is not None:
        session.commit()
    return response


@router.post("/onboard", response_model=GrammarCatalogListResponse)
def post_grammar_catalog_onboard(
    payload: GrammarCatalogOnboardBody = Body(default_factory=GrammarCatalogOnboardBody),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Pin the current user to a catalog model (latest if omitted) for their language pair."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    native_code = str(current_user.lang_native or "").strip().lower()
    learning_code = str(current_user.lang_learning or "").strip().lower()
    if len(native_code) < 2 or len(learning_code) < 2:
        raise HTTPException(status_code=400, detail="User languages not set")
    validate_language_codes(session, [learning_code, native_code])
    try:
        onboard_user_catalog(
            session,
            user_id=uid,
            native_language_code=native_code,
            learning_language_code=learning_code,
            model=payload.model,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar catalog not found") from None
    session.commit()
    return build_grammar_catalog_list_response(
        session,
        learning_language_code=learning_code,
        native_language_code=native_code,
        user_id=uid,
    )


@router.post(
    "/articles/{grammar_article_id}/reading/start",
    response_model=GrammarReadingProgressResponse,
)
async def post_grammar_reading_start(
    grammar_article_id: int,
    body: GrammarReadingSessionBody = Body(default_factory=GrammarReadingSessionBody),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Begin or continue a reading segment. Path id is grammar_catalog.id."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        row, _created = reading_start(
            session,
            user_id=uid,
            grammar_catalog_id=grammar_article_id,
            credit_read_seconds=body.credit_read_seconds,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


@router.post(
    "/articles/{grammar_article_id}/reading/stop",
    response_model=GrammarReadingProgressResponse,
)
async def post_grammar_reading_stop(
    grammar_article_id: int,
    body: GrammarReadingSessionBody = Body(default_factory=GrammarReadingSessionBody),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """End the current reading segment (authenticated). Path id is grammar_catalog.id."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        row = reading_stop(
            session,
            user_id=uid,
            grammar_catalog_id=grammar_article_id,
            credit_read_seconds=body.credit_read_seconds,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    if row is None:
        catalog = session.get(GrammarCatalog, grammar_article_id)
        source = article_source_for_catalog(session, catalog) if catalog is not None else None
        if catalog is None or source is None or not catalog_has_article(source):
            raise HTTPException(status_code=404, detail="Grammar article not found")
        return GrammarReadingProgressResponse(
            grammar_article_id=grammar_article_id,
            total_read_seconds=0,
            article_read=False,
        )
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


@router.patch("/articles/{grammar_article_id}/favorite", response_model=GrammarReadingProgressResponse)
async def patch_grammar_article_favorite(
    grammar_article_id: int,
    body: GrammarArticleFavoriteBody,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Set favorite. Path id is grammar_catalog.id."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        row = set_favorite(
            session,
            user_id=uid,
            grammar_catalog_id=grammar_article_id,
            is_favorite=body.is_favorite,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


@router.patch("/articles/{grammar_article_id}/read", response_model=GrammarReadingProgressResponse)
async def patch_grammar_article_read(
    grammar_article_id: int,
    body: GrammarArticleReadBody,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Mark the article lesson finished or unfinished. Path id is grammar_catalog.id."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        row = set_article_read(
            session,
            user_id=uid,
            grammar_catalog_id=grammar_article_id,
            is_read=body.is_read,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    if row is None:
        return GrammarReadingProgressResponse(
            grammar_article_id=grammar_article_id,
            total_read_seconds=0,
            article_read=False,
        )
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


def _grammar_article_response(
    session: Session,
    catalog: GrammarCatalog,
    current_user: User | None,
) -> GrammarArticleResponse:
    total_read = 0
    read_flag = False
    if current_user is not None and current_user.id is not None and catalog.id is not None:
        ug_map = user_grammar_map_for_catalogs(
            session,
            user_id=int(current_user.id),
            grammar_catalog_ids=[int(catalog.id)],
        )
        ug = ug_map.get(int(catalog.id))
        if ug is not None:
            total_read = int(ug.total_read_seconds)
            read_flag = article_read_from_row(ug)

    source = article_source_for_catalog(session, catalog)
    order = user_model_order(current_user, "text")
    article = pick_article(versions_of(session, source), order)
    return GrammarArticleResponse(
        id=int(catalog.id) if catalog.id is not None else 0,
        title=(article.title.strip() if article else "") or feature_article_title(source),
        description=(article.article_description.strip() if article else "")
        or feature_article_description(source),
        text=str(article.text if article else source.text or "").strip(),
        total_read_seconds=total_read,
        article_read=read_flag,
        quiz=assemble_quiz_for_catalog(
            session,
            source,
            user_id=int(current_user.id)
            if current_user is not None and current_user.id is not None
            else None,
            order=order,
        ),
    )


def _article_row_for_admin(session: Session, grammar_catalog_id: int) -> GrammarCatalog:
    catalog = session.get(GrammarCatalog, grammar_catalog_id)
    if catalog is None:
        raise HTTPException(status_code=404, detail="Grammar article not found")
    source = article_source_for_catalog(session, catalog)
    if not catalog_has_article(source):
        raise HTTPException(status_code=404, detail="Grammar article not found")
    return source


@router.get("/{grammar_catalog_id}/article", response_model=GrammarArticleResponse)
async def get_grammar_article(
    grammar_catalog_id: int,
    language_code: str = Query(
        ...,
        min_length=2,
        max_length=8,
        description="Native language code (must match grammar_catalog.native_language_code)",
    ),
    session: Session = Depends(get_session),
    current_user: User | None = Depends(get_current_user_optional),
):
    """Fetch the article for a grammar catalog feature. Response id is the catalog id.

    Catalog rows without LLM article text still return title/description
    (YAML description when the article blurb is empty) and an empty body.
    """
    code = language_code.strip().lower()
    validate_language_codes(session, [code])

    catalog = session.get(GrammarCatalog, grammar_catalog_id)
    if catalog is None or str(catalog.native_language_code or "").strip().lower() != code:
        raise HTTPException(status_code=404, detail="Grammar article not found")

    return _grammar_article_response(session, catalog, current_user)


@router.post(
    "/course-practice-session",
    response_model=GrammarPracticeSessionResponse,
)
async def post_course_practice_session(
    background_tasks: BackgroundTasks,
    body: GrammarCoursePracticeSessionBody = Body(
        default_factory=GrammarCoursePracticeSessionBody
    ),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Practice-only quiz from read articles, or enqueue a practice top-up."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    native_code = str(current_user.lang_native or "").strip().lower()
    learning_code = str(current_user.lang_learning or "").strip().lower()
    result = start_course_practice_session(
        session,
        user_id=uid,
        learning_language_code=learning_code,
        native_language_code=native_code,
        timezone_str=current_user.timezone,
        grammar_catalog_ids=body.grammar_catalog_ids,
        order=user_model_order(current_user, "text"),
    )
    if result.should_generate:
        await _enqueue_practice_top_up(
            result.generate_catalog_id, background_tasks, result.generate_model
        )
    return GrammarPracticeSessionResponse(
        status=result.status,
        questions=result.questions,
    )


@router.post(
    "/{grammar_catalog_id}/practice-session",
    response_model=GrammarPracticeSessionResponse,
)
async def post_grammar_practice_session(
    grammar_catalog_id: int,
    background_tasks: BackgroundTasks,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Start a practice-only quiz session, or enqueue a shared practice top-up."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        result = start_practice_session(
            session,
            user_id=uid,
            catalog_id=grammar_catalog_id,
            timezone_str=current_user.timezone,
            order=user_model_order(current_user, "text"),
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    if result.should_generate:
        await _enqueue_practice_top_up(
            result.generate_catalog_id, background_tasks, result.generate_model
        )
    return GrammarPracticeSessionResponse(
        status=result.status,
        questions=result.questions,
    )


@router.post(
    "/{grammar_catalog_id}/regenerate-article",
    response_model=GrammarArticleResponse,
)
def post_regenerate_grammar_article(
    grammar_catalog_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_admin_user),
):
    """Admin: rewrite the article body without deleting existing quiz questions."""
    source = _article_row_for_admin(session, grammar_catalog_id)
    try:
        regenerate_article_preserving_quiz(session, source)
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    except ArticleGenerationError as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to regenerate grammar article",
        ) from exc
    session.commit()
    catalog = session.get(GrammarCatalog, grammar_catalog_id)
    if catalog is None:
        raise HTTPException(status_code=404, detail="Grammar article not found")
    return _grammar_article_response(session, catalog, current_user)


@router.post(
    "/{grammar_catalog_id}/generate-practice-questions",
    response_model=GrammarPracticeSessionResponse,
)
async def post_generate_practice_questions(
    grammar_catalog_id: int,
    background_tasks: BackgroundTasks,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_admin_user),
):
    """Admin: enqueue the same practice-only top-up used when Practice is short on questions."""
    source = _article_row_for_admin(session, grammar_catalog_id)
    source_id = int(source.id) if source.id is not None else 0
    if source_id <= 0:
        raise HTTPException(status_code=404, detail="Grammar article not found")
    model = set_model(session, source, user_model_order(current_user, "text"))
    if count_practice_questions(session, source_id, model) >= MAX_PRACTICE_QUESTIONS_PER_ARTICLE:
        return GrammarPracticeSessionResponse(status="exhausted", questions=[])
    await _enqueue_practice_top_up(source_id, background_tasks, model)
    return GrammarPracticeSessionResponse(status="generating", questions=[])


@router.post(
    "/questions/{grammar_question_id}/answers",
    response_model=GrammarQuestionAnswerResponse,
)
async def post_grammar_question_answer(
    grammar_question_id: int,
    body: GrammarQuestionAnswerBody,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Record one quiz attempt (authenticated). Append-only; retries are extra rows."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        event = record_question_answer(
            session,
            user_id=uid,
            grammar_question_id=grammar_question_id,
            succeeded=body.succeeded,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar question not found") from None
    return GrammarQuestionAnswerResponse(
        id=int(event.id) if event.id is not None else 0,
        grammar_question_id=int(event.grammar_question_id),
        succeeded=bool(event.succeeded),
        answered_at=event.answered_at,
    )


@router.patch(
    "/questions/{grammar_question_id}/feedback",
    response_model=GrammarQuestionFeedbackResponse,
)
async def patch_grammar_question_feedback(
    grammar_question_id: int,
    body: GrammarQuestionFeedbackBody,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Set liked/disliked on the user's latest attempt for this question."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        event = set_question_feedback(
            session,
            user_id=uid,
            grammar_question_id=grammar_question_id,
            liked=body.liked,
            disliked=body.disliked,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar question not found") from None
    return GrammarQuestionFeedbackResponse(
        id=int(event.id) if event.id is not None else 0,
        grammar_question_id=int(event.grammar_question_id),
        liked=bool(event.liked),
        disliked=bool(event.disliked),
    )


@router.get(
    "/{grammar_catalog_id}/tagged-lemmas",
    response_model=GrammarTaggedLemmasResponse,
)
async def get_tagged_lemmas_for_grammar_feature(
    grammar_catalog_id: int,
    session: Session = Depends(get_session),
    current_user: User | None = Depends(get_current_user_optional),
):
    """
    Return tagged lemmas for the grammar article example carousel (at most ten).

    Sorted by primary tag first, then confidence descending, then lemma id for ties.

    "Access" matches Dictionary-style concept visibility (own concepts + subscribed/shared topics).
    """
    if current_user is None or current_user.id is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
        )

    try:
        return build_tagged_lemmas_response(
            session,
            grammar_catalog_id=grammar_catalog_id,
            user_id=int(current_user.id),
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar feature not found") from None
