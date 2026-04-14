"""
Lemma CRUD endpoints.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status, Request
from sqlmodel import Session, select
from sqlalchemy.exc import IntegrityError
from datetime import datetime, timezone
from typing import List, Optional
import logging
from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import Lemma, Concept, UserLemma, User
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.grammar_article import GrammarArticle
from app.services.dictionary_service import fetch_cefr_by_grammar_catalog_ids
from app.schemas.lemma import (
    LemmaResponse,
    LemmaWithUserDataResponse,
    LemmaGrammarTagResponse,
    CreateLemmaRequest,
    UpdateLemmaRequest,
    JobStatusResponse,
    BatchJobStatusRequest,
    BatchJobStatusResponse,
)
from app.schemas.concept import (
    CreateConceptRequest,
    CreateConceptJobResponse,
    ConceptResponse,
    GenerateLemmasForConceptsRequest,
    GenerateLemmasForConceptsJobResponse,
)
from app.utils.text_utils import ensure_capitalized, normalize_lemma_term
from app.services.lemma_service import (
    validate_language_codes,
    find_concept_by_term,
)
from app.services.lemma_script_service import upsert_default_script_text_for_language
from app.services.lemma_script_service import (
    build_lemma_script_payloads,
    normalize_script_text_request,
    validate_and_collect_script_texts,
    upsert_lemma_scripts,
)
from app.services.subscription_service import is_user_subscriber
from app.services.concept_service import (
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
    user_can_edit_concept,
)
from app.services import job_queue as jq
from app.core.dependencies import get_redis

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lemmas", tags=["lemmas"])


def _build_lemma_response(
    lemma: Lemma,
    script_texts: list[dict[str, object]] | None = None,
) -> LemmaResponse:
    resolved_script_texts = script_texts or []
    default_text = ""
    for row in resolved_script_texts:
        if row.get("is_default") is True:
            default_text = str(row.get("text") or "").strip()
            break
    if not default_text and resolved_script_texts:
        default_text = str(resolved_script_texts[0].get("text") or "").strip()

    return LemmaResponse(
        id=lemma.id,
        concept_id=lemma.concept_id,
        language_code=lemma.language_code,
        translation=ensure_capitalized(default_text) if default_text else "",
        script_texts=resolved_script_texts,
        description=lemma.description,
        ipa=lemma.ipa,
        notes=lemma.notes,
    )


@router.get("", response_model=List[LemmaResponse])
async def get_lemmas(
    skip: int = 0,
    limit: int = 100,
    concept_id: Optional[int] = None,
    language_code: Optional[str] = None,
    session: Session = Depends(get_session)
):
    """
    Get lemmas with optional filtering.
    
    Args:
        skip: Number of lemmas to skip
        limit: Maximum number of lemmas to return
        concept_id: Optional filter by concept ID
        language_code: Optional filter by language code
    
    Returns:
        List of lemmas
    """
    query = select(Lemma)
    
    if concept_id is not None:
        query = query.where(Lemma.concept_id == concept_id)
    
    if language_code is not None:
        query = query.where(Lemma.language_code == language_code.lower())
    
    lemmas = session.exec(
        query.offset(skip).limit(limit).order_by(Lemma.created_at.desc())
    ).all()
    script_payloads = build_lemma_script_payloads(session, [lemma.id for lemma in lemmas if lemma.id is not None])

    return [_build_lemma_response(lemma, script_payloads.get(lemma.id, [])) for lemma in lemmas]


@router.get("/concept/{concept_id}", response_model=List[LemmaWithUserDataResponse])
async def get_lemmas_by_concept_id(
    concept_id: int,
    native_language_code: Optional[str] = None,
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """
    Get all lemmas for a given concept ID, optionally with user lemma data.
    
    Args:
        concept_id: The concept ID
        current_user: Optional authenticated user to include user lemma data
    
    Returns:
        List of lemmas associated with the concept, with optional user lemma data
    """
    # Verify that the concept exists
    concept = session.get(Concept, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Concept not found"
        )
    
    # Get all lemmas for this concept
    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == concept_id).order_by(Lemma.created_at.desc())
    ).all()
    script_payloads = build_lemma_script_payloads(session, [lemma.id for lemma in lemmas if lemma.id is not None])
    
    # If user is authenticated, fetch user lemma data for each lemma
    user_id = current_user.id if current_user else None
    user_lemma_map = {}
    if user_id is not None:
        lemma_ids = [lemma.id for lemma in lemmas]
        if lemma_ids:
            user_lemmas = session.exec(
                select(UserLemma).where(
                    UserLemma.lemma_id.in_(lemma_ids),  # type: ignore
                    UserLemma.user_id == user_id
                )
            ).all()
            user_lemma_map = {ul.lemma_id: ul for ul in user_lemmas}

    # Fetch grammar tags per lemma and map catalog IDs to localized article titles.
    grammar_tags_by_lemma_id: dict[int, list[LemmaGrammarTagResponse]] = {}
    native_code = (native_language_code or "").strip().lower()
    if native_code:
        validate_language_codes(session, [native_code])
    elif current_user is not None:
        native_code = (current_user.lang_native or "").strip().lower()
    lemma_ids = [lemma.id for lemma in lemmas]
    if lemma_ids and native_code:
        tag_rows = session.exec(
            select(
                GrammarCatalogLemma.lemma_id,
                GrammarCatalogLemma.grammar_catalog_id,
                GrammarCatalogLemma.confidence_score,
                GrammarCatalogLemma.is_primary,
            )
            .where(GrammarCatalogLemma.lemma_id.in_(lemma_ids))  # type: ignore[arg-type]
            .order_by(
                GrammarCatalogLemma.lemma_id.asc(),
                GrammarCatalogLemma.is_primary.desc(),
                GrammarCatalogLemma.confidence_score.desc(),
            )
        ).all()

        catalog_ids = sorted({
            int(row.grammar_catalog_id)
            for row in tag_rows
            if row.grammar_catalog_id is not None
        })
        article_title_by_catalog_id: dict[int, str] = {}
        if catalog_ids:
            articles = session.exec(
                select(GrammarArticle.grammar_catalog_id, GrammarArticle.title)
                .where(GrammarArticle.language_code == native_code)
                .where(GrammarArticle.grammar_catalog_id.in_(catalog_ids))
            ).all()
            article_title_by_catalog_id = {
                int(row.grammar_catalog_id): str(row.title or "").strip()
                for row in articles
            }

        cefr_by_catalog_id = fetch_cefr_by_grammar_catalog_ids(
            session, catalog_ids
        )

        for row in tag_rows:
            grammar_catalog_id = int(row.grammar_catalog_id)
            title = article_title_by_catalog_id.get(grammar_catalog_id, "").strip()
            if not title:
                # Skip unlabeled badges when no localized grammar article exists.
                continue
            lemma_id = int(row.lemma_id)
            cefr_val = cefr_by_catalog_id.get(grammar_catalog_id, "").strip()
            grammar_tags_by_lemma_id.setdefault(lemma_id, []).append(
                LemmaGrammarTagResponse(
                    grammar_catalog_id=grammar_catalog_id,
                    title=title,
                    confidence_score=float(row.confidence_score),
                    is_primary=bool(row.is_primary),
                    cefr=cefr_val or None,
                )
            )
    
    # Build response with optional user lemma data
    result = []
    for lemma in lemmas:
        user_lemma = user_lemma_map.get(lemma.id)
        
        lemma_data = {
            'id': lemma.id,
            'concept_id': lemma.concept_id,
            'language_code': lemma.language_code,
            'translation': _build_lemma_response(
                lemma,
                script_payloads.get(lemma.id, []),
            ).translation,
            'script_texts': script_payloads.get(lemma.id, []),
            'description': lemma.description,
            'ipa': lemma.ipa,
            'notes': lemma.notes,
        }
        
        # Add user lemma data if available (serialize as UTC so clients show correct "ago" / "in X")
        if user_lemma:
            last_review = user_lemma.last_review_time
            next_review = user_lemma.next_review_at
            if last_review is not None and last_review.tzinfo is None:
                last_review = last_review.replace(tzinfo=timezone.utc)
            if next_review is not None and next_review.tzinfo is None:
                next_review = next_review.replace(tzinfo=timezone.utc)
            lemma_data['user_lemma_id'] = user_lemma.id
            lemma_data['leitner_bin'] = user_lemma.leitner_bin
            lemma_data['last_review_time'] = last_review
            lemma_data['next_review_at'] = next_review
        lemma_data['grammar_tags'] = grammar_tags_by_lemma_id.get(lemma.id, [])
        
        result.append(LemmaWithUserDataResponse(**lemma_data))
    
    return result


@router.post("", response_model=LemmaResponse, status_code=status.HTTP_201_CREATED)
async def create_lemma(
    request: CreateLemmaRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Create a lemma for an existing concept (user-provided phrase, no LLM).
    Requires authentication; concept must belong to the current user.
    """
    concept = session.get(Concept, request.concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Concept not found",
        )
    if not user_can_edit_concept(session, request.concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )
    validate_language_codes(session, [request.language_code.lower()])
    request_script_texts = normalize_script_text_request(request.script_texts)
    script_payload_dict = {
        "term": request.translation,
        "scripts": request_script_texts,
    }
    normalized_script_texts, default_script_code = validate_and_collect_script_texts(
        session=session,
        language_code=request.language_code.lower(),
        llm_data=script_payload_dict,
    )
    term = normalize_lemma_term(normalized_script_texts[default_script_code])
    term = ensure_capitalized(term)
    lemma = Lemma(
        concept_id=request.concept_id,
        language_code=request.language_code.lower(),
        term=term,
        ipa=(request.ipa or "").strip() or None,
        description=(request.description or "").strip() or None,
        status="active",
        source="user",
    )
    try:
        session.add(lemma)
        session.flush()
        upsert_lemma_scripts(session, lemma.id, normalized_script_texts)
        session.commit()
        session.refresh(lemma)
    except IntegrityError as e:
        session.rollback()
        error_str = str(e).lower()
        if "unique constraint" in error_str or "uq_lemma_concept_language_term" in str(e):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A lemma for this concept and language already exists with the same phrase",
            ) from e
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Failed to create lemma",
        ) from e
    return LemmaResponse(
        id=lemma.id,
        concept_id=lemma.concept_id,
        language_code=lemma.language_code,
        translation=_build_lemma_response(
            lemma,
            build_lemma_script_payloads(session, [lemma.id]).get(lemma.id, []),
        ).translation,
        script_texts=build_lemma_script_payloads(session, [lemma.id]).get(lemma.id, []),
        description=lemma.description,
        ipa=lemma.ipa,
        notes=lemma.notes,
    )


@router.post("/generate")
async def generate_lemmas_for_concept(
    http_request: Request,
    session: Session = Depends(get_session),
    redis=Depends(get_redis),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """
    Generate lemmas for concepts in multiple languages.
    
    This endpoint can handle two types of requests:
    1. CreateConceptRequest: Finds an existing concept by term and generates lemmas (now async)
    2. GenerateLemmasForConceptsRequest: Generates lemmas for specified concept IDs (async)
    
    Args:
        http_request: FastAPI Request object to inspect the body
        session: Database session
    
    Returns:
        CreateConceptJobResponse or GenerateLemmasForConceptsJobResponse (with job IDs)
    """
    # Parse the request body
    body = await http_request.json()
    
    # Check if this is a GenerateLemmasForConceptsRequest (has concept_ids)
    if 'concept_ids' in body:
        # Handle GenerateLemmasForConceptsRequest (requires auth and applies quota)
        if current_user is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Authentication required",
            )
        request = GenerateLemmasForConceptsRequest(**body)
        return await _generate_lemmas_for_concepts_list(request, session, redis, current_user)
    
    # Handle CreateConceptRequest (now uses async queue)
    request = CreateConceptRequest(**body)
    # Validate term is not empty
    term_stripped = request.term.strip()
    if not term_stripped:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Term cannot be empty"
        )
    
    # Validate languages
    if not request.languages or len(request.languages) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one language must be specified"
        )
    
    # Validate all language codes exist
    language_codes = [lang.lower() for lang in request.languages]
    validate_language_codes(session, language_codes)
    
    # Find existing concept matching the term
    concept = find_concept_by_term(session, term_stripped, request.user_id)
    
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No concept found with term '{term_stripped}'. Please create the concept first."
        )
    
    logger.info(f"Found concept {concept.id} for term '{term_stripped}' (user_id={concept.user_id}, has_description={concept.description is not None})")
    
    # Use concept's description if available, otherwise use core_meaning_en from request
    description_for_llm = concept.description if concept.description and concept.description.strip() else request.core_meaning_en
    attribution_for_llm = concept.attribution.strip() if concept.attribution and concept.attribution.strip() else None

    # Enqueue jobs for each language immediately (no LLM calls here)
    job_ids = []
    for lang_code in language_codes:
        try:
            job_id = await jq.enqueue_lemma_job(
                redis,
                term=term_stripped,
                target_language=lang_code,
                description=description_for_llm,
                attribution=attribution_for_llm,
                concept_id=concept.id,
            )
            job_ids.append(job_id)
            logger.info(f"Enqueued job {job_id} for concept {concept.id}, language {lang_code}")
        except Exception as e:
            logger.error(f"Error enqueueing job for concept {concept.id}, language {lang_code}: {str(e)}")
            continue
    
    if not job_ids:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to enqueue any lemma generation jobs"
        )
    
    logger.info(f"Enqueued {len(job_ids)} jobs for concept {concept.id}")
    
    concept_response = ConceptResponse.model_validate(concept)
    
    return CreateConceptJobResponse(
        concept=concept_response,
        job_ids=job_ids,
        total_jobs=len(job_ids),
        message=f"Enqueued {len(job_ids)} lemma generation jobs. Use /lemmas/status-batch to check progress."
    )


async def _generate_lemmas_for_concepts_list(
    request: GenerateLemmasForConceptsRequest,
    session: Session,
    redis,
    current_user: User,
):
    """
    Internal function to generate lemmas for multiple concepts.
    Now uses background queue for non-blocking generation.
    Requires authenticated user; enforces ownership and daily quota.
    
    Args:
        request: GenerateLemmasForConceptsRequest with concept_ids and languages
        session: Database session
        current_user: Authenticated user (for ownership and quota)
    
    Returns:
        GenerateLemmasForConceptsJobResponse with job IDs for tracking
    """
    # Validate concept_ids
    if not request.concept_ids or len(request.concept_ids) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one concept ID must be specified"
        )
    
    # Validate languages
    if not request.languages or len(request.languages) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one language must be specified"
        )
    
    # Validate all language codes exist
    language_codes = [lang.lower() for lang in request.languages]
    validate_language_codes(session, language_codes)
    
    # Verify all concepts exist and current user can edit them (owner or shared topic)
    concepts = []
    for concept_id in request.concept_ids:
        concept = session.get(Concept, concept_id)
        if not concept:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Concept with id {concept_id} not found"
            )
        if not user_can_edit_concept(session, concept_id, current_user.id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Concept does not belong to you",
            )
        concepts.append(concept)
    
    # Generation of lemmas: 1 quota per card — but only when the card already has lemmas.
    # Initial lemma fill (0 → 2 lemmas) is part of "creation" and already counted at concept create.
    from sqlalchemy import func
    concepts_that_need_quota = []
    for concept in concepts:
        count = session.exec(
            select(func.count(Lemma.id)).where(Lemma.concept_id == concept.id)
        ).one()
        if (count or 0) > 0:
            concepts_that_need_quota.append(concept)
    created_today = get_daily_concept_creation_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    limit = get_daily_concept_limit(is_user_subscriber(session, current_user.id))
    if created_today + len(concepts_that_need_quota) > limit:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Daily limit reached ({limit} cards per day). Resets at midnight in your timezone.",
        )
    for _ in concepts_that_need_quota:
        log_concept_creation_for_quota(session, current_user.id)
    if concepts_that_need_quota:
        session.commit()

    # Enqueue jobs immediately without checking for existing lemmas
    # The worker will check for existing lemmas and skip if complete
    job_ids = []
    for concept in concepts:
        term = concept.term
        description = concept.description.strip() if concept.description and concept.description.strip() else None
        attribution = concept.attribution.strip() if concept.attribution and concept.attribution.strip() else None

        if not term or not term.strip():
            logger.warning(f"Concept {concept.id} has no term, skipping")
            continue

        for lang_code in language_codes:
            try:
                job_id = await jq.enqueue_lemma_job(
                    redis,
                    term=term.strip(),
                    target_language=lang_code,
                    description=description,
                    attribution=attribution,
                    concept_id=concept.id,
                )
                job_ids.append(job_id)
                logger.info(f"Enqueued job {job_id} for concept {concept.id}, language {lang_code}")
            except Exception as e:
                logger.error(f"Error enqueueing job for concept {concept.id}, language {lang_code}: {str(e)}")
                continue
    
    logger.info(f"Enqueued {len(job_ids)} jobs for {len(concepts)} concepts")
    
    return GenerateLemmasForConceptsJobResponse(
        job_ids=job_ids,
        total_jobs=len(job_ids),
        message=f"Enqueued {len(job_ids)} lemma generation jobs. Use /lemmas/status-batch to check progress."
    )


@router.get("/status/{job_id}", response_model=JobStatusResponse)
async def get_lemma_generation_status(
    job_id: str,
    redis=Depends(get_redis),
):
    """
    Get the status of a lemma generation job.
    
    Args:
        job_id: The job ID returned from /lemmas/generate
    
    Returns:
        Job status including result if completed
    """
    job_status = await jq.get_job_status(redis, job_id)
    
    if not job_status:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Job {job_id} not found"
        )
    
    # Convert result dict to GenerateLemmaResponse if present
    from app.schemas.lemma import GenerateLemmaResponse
    result = None
    if job_status.get('result'):
        result_data = job_status['result']
        result = GenerateLemmaResponse(
            term=result_data.get('term'),
            ipa=result_data.get('ipa'),
            description=result_data.get('description'),
            token_usage=result_data.get('token_usage'),
        )

    return JobStatusResponse(
        job_id=job_status['job_id'],
        status=job_status['status'],
        term=job_status['term'],
        target_language=job_status['target_language'],
        created_at=job_status['created_at'],
        started_at=job_status.get('started_at'),
        completed_at=job_status.get('completed_at'),
        result=result,
        error=job_status.get('error'),
    )


@router.post("/status-batch", response_model=BatchJobStatusResponse)
async def get_batch_lemma_generation_status(
    request: BatchJobStatusRequest,
    redis=Depends(get_redis),
):
    """
    Get the status of multiple lemma generation jobs.
    
    Args:
        request: Request containing list of job IDs
    
    Returns:
        List of job statuses
    """
    from app.schemas.lemma import GenerateLemmaResponse

    job_statuses_data = await jq.get_batch_status(redis, request.job_ids)
    job_statuses = []
    for job_status in job_statuses_data:
        if job_status.get("status") == "not_found":
            job_statuses.append(JobStatusResponse(
                job_id=job_status["job_id"],
                status="not_found",
                term="",
                target_language="",
                created_at="",
                started_at=None,
                completed_at=None,
                result=None,
                error=None,
            ))
            continue
        # Convert result dict to GenerateLemmaResponse if present
        result = None
        if job_status.get('result'):
                result_data = job_status['result']
                result = GenerateLemmaResponse(
                    term=result_data.get('term'),
                    ipa=result_data.get('ipa'),
                    description=result_data.get('description'),
                    token_usage=result_data.get('token_usage'),
                )
        job_statuses.append(JobStatusResponse(
                job_id=job_status['job_id'],
                status=job_status['status'],
                term=job_status['term'],
                target_language=job_status['target_language'],
                created_at=job_status['created_at'],
                started_at=job_status.get('started_at'),
                completed_at=job_status.get('completed_at'),
            result=result,
            error=job_status.get('error'),
        ))
    return BatchJobStatusResponse(jobs=job_statuses)


@router.get("/{lemma_id}", response_model=LemmaResponse)
async def get_lemma(
    lemma_id: int,
    session: Session = Depends(get_session)
):
    """
    Get a lemma by ID.
    
    Args:
        lemma_id: The lemma ID
    
    Returns:
        The lemma
    """
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Lemma not found"
        )
    
    return _build_lemma_response(
        lemma,
        build_lemma_script_payloads(session, [lemma.id]).get(lemma.id, []),
    )


@router.put("/{lemma_id}", response_model=LemmaResponse)
async def update_lemma(
    lemma_id: int,
    request: UpdateLemmaRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Update a lemma's translation and description.
    Requires authentication; user must own the concept or have edit access via a shared topic.
    """
    # Get the lemma
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Lemma not found"
        )
    if not user_can_edit_concept(session, lemma.concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )

    normalized_script_texts: dict[str, str] | None = None
    default_script_code: str | None = None
    if request.script_texts is not None:
        request_script_texts = normalize_script_text_request(request.script_texts)
        payload = {
            "term": request.translation or lemma.term,
            "scripts": request_script_texts,
        }
        normalized_script_texts, default_script_code = validate_and_collect_script_texts(
            session=session,
            language_code=lemma.language_code,
            llm_data=payload,
        )

    # Check if translation update would create a duplicate
    if request.translation is not None:
        new_term = normalize_lemma_term(request.translation)
        new_term = ensure_capitalized(new_term)
        
        # Check if another lemma with same concept_id, language_code, and term already exists
        existing_lemma = session.exec(
            select(Lemma).where(
                Lemma.concept_id == lemma.concept_id,
                Lemma.language_code == lemma.language_code,
                Lemma.term == new_term,
                Lemma.id != lemma_id  # Exclude the current lemma
            )
        ).first()
        
        if existing_lemma:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"A lemma with the same concept_id, language_code, and term already exists (lemma_id: {existing_lemma.id})"
            )
        
        lemma.term = new_term
        lemma.updated_at = datetime.now(timezone.utc)
        lemma.updated_by_user_id = current_user.id
    elif normalized_script_texts is not None and default_script_code is not None:
        default_text = normalized_script_texts.get(default_script_code)
        if default_text:
            lemma.term = ensure_capitalized(normalize_lemma_term(default_text))
            lemma.updated_at = datetime.now(timezone.utc)
            lemma.updated_by_user_id = current_user.id
    
    if request.description is not None:
        lemma.description = request.description.strip()
        lemma.updated_at = datetime.now(timezone.utc)
        lemma.updated_by_user_id = current_user.id
    
    if request.ipa is not None:
        lemma.ipa = request.ipa.strip() or None
        lemma.updated_at = datetime.now(timezone.utc)
        lemma.updated_by_user_id = current_user.id
    
    try:
        session.add(lemma)
        if normalized_script_texts is not None:
            upsert_lemma_scripts(session, lemma.id, normalized_script_texts)
        elif request.translation is not None:
            upsert_default_script_text_for_language(
                session=session,
                lemma_id=lemma.id,
                language_code=lemma.language_code,
                text=lemma.term,
            )
        session.commit()
        session.refresh(lemma)
    except IntegrityError as e:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Failed to update lemma: duplicate constraint violation"
        ) from e
    
    return _build_lemma_response(
        lemma,
        build_lemma_script_payloads(session, [lemma.id]).get(lemma.id, []),
    )


@router.delete("/{lemma_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_lemma(
    lemma_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Delete a lemma and all its associated user lemmas.
    Requires authentication; user must own the concept or have edit access via a shared topic.
    """
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Lemma not found"
        )
    if not user_can_edit_concept(session, lemma.concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )

    # Delete all UserLemmas that reference this lemma
    from app.models.models import UserLemma
    user_lemmas = session.exec(
        select(UserLemma).where(UserLemma.lemma_id == lemma_id)
    ).all()
    
    for user_lemma in user_lemmas:
        session.delete(user_lemma)
    
    # Delete the lemma
    session.delete(lemma)
    
    session.commit()
    
    return None
