"""
Dictionary endpoints for retrieving paired dictionary items.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends
from sqlmodel import Session, select
from sqlalchemy import func, or_
from app.core.database import get_session
from app.core.security import get_current_user_optional
from app.models.models import Concept, Lemma, User
from app.schemas.concept import DictionaryResponse
from app.schemas.filter import (
    DictionaryFilterRequest,
    FilterConfig,
    GeneratePreviewCountsResponse,
    LemmaCountByLanguage,
    TopicCountsRequest,
    TopicCountsResponse,
)
from app.services.concept_service import get_generate_preview_counts
from app.services.grammar_breakdown_service import (
    batch_cached_breakdown_responses_for_dictionary,
)
from app.services.dictionary_service import (
    validate_request_parameters,
    apply_sorting,
    build_paired_dictionary_items,
    calculate_concepts_with_all_visible_languages,
    preload_grammar_tags_for_lemmas,
)
from app.services.lemma_script_service import build_lemma_script_payloads
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.filter_service import (
    build_filtered_query,
    count_concepts_without_topic,
    get_visible_language_codes,
)
router = APIRouter(prefix="/dictionary", tags=["dictionary"])


def _concept_id_column_or_none(subquery):
    """Best-effort lookup for concept id column on a subquery."""
    for key in ("id", "concept_id"):
        col = subquery.c.get(key)
        if col is not None:
            return col
    return None


@router.post("/generate-preview", response_model=GeneratePreviewCountsResponse)
async def get_generate_preview(
    request: DictionaryFilterRequest,
    session: Session = Depends(get_session),
):
    """
    Get counts of cards affected and lemmas per language for lemma generation.
    Uses the same filters as the dictionary endpoint. Lightweight count-only queries.
    """
    visible_codes = get_visible_language_codes(request.filter_config)
    if not visible_codes:
        return GeneratePreviewCountsResponse(
            total_affected_cards=0,
            lemmas_per_language=[],
        )
    total, per_lang = get_generate_preview_counts(
        session, request.filter_config, visible_codes
    )
    lemmas_per_language = [
        LemmaCountByLanguage(language_code=lang, count=count)
        for lang, count in per_lang
    ]
    return GeneratePreviewCountsResponse(
        total_affected_cards=total,
        lemmas_per_language=lemmas_per_language,
    )


@router.post("/topic-counts", response_model=TopicCountsResponse)
async def get_topic_counts(
    request: TopicCountsRequest,
    session: Session = Depends(get_session),
):
    """
    Return concept count per topic in one request. Replaces N calls to GET dictionary with page_size=1.
    Each item can have topic_id and optional user_id (e.g. topic creator) for visibility.
    """
    if not request.visible_language_codes:
        return TopicCountsResponse(counts={})
    visible_languages = ",".join(request.visible_language_codes)
    counts = {}
    for item in request.items:
        filter_config = FilterConfig(
            user_id=item.user_id,
            visible_languages=visible_languages,
            topic_ids=str(item.topic_id),
            include_without_topic=False,
        )
        concept_query = build_filtered_query(filter_config)
        concept_subquery = concept_query.subquery()
        concept_id_col = _concept_id_column_or_none(concept_subquery)
        if concept_id_col is not None:
            total_count_query = select(func.count(func.distinct(concept_id_col)))
        else:
            total_count_query = select(func.count()).select_from(concept_subquery)
        total = session.exec(total_count_query).one()
        counts[str(item.topic_id)] = total
    return TopicCountsResponse(counts=counts)


@router.post("", response_model=DictionaryResponse)
async def get_dictionary(
    request: DictionaryFilterRequest,
    current_user: User | None = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """
    Get all concepts with lemmas for visible languages, with search and pagination.
    Optimized to do filtering, sorting, and pagination at the database level.
    User progress data (bin, last review, next review) is always for the logged-in user when authenticated.
    
    Args:
        request: DictionaryFilterRequest containing filter_config, page, page_size, and sort_by
        current_user: Optional authenticated user; when set, user_lemma_script data uses this user's ID
    """
    # Validate and parse parameters
    validate_request_parameters(request.sort_by, request.page, request.page_size)
    
    # Get visible language codes for later use
    visible_language_codes = get_visible_language_codes(request.filter_config)
    
    # Build filtered query using FilterConfig
    concept_query = build_filtered_query(request.filter_config)

    # Get total count before pagination (for concepts matching search)
    # Count distinct concepts to avoid any potential duplicates
    # At this point, concept_query has all filters applied (may include joins from topic filter)
    # So we need to count distinct concept IDs
    concept_subquery = concept_query.subquery()
    concept_id_col = _concept_id_column_or_none(concept_subquery)
    if concept_id_col is not None:
        total_count_query = select(func.count(func.distinct(concept_id_col)))
    else:
        total_count_query = select(func.count()).select_from(concept_subquery)
    total = session.exec(total_count_query).one()
    
    # Get distinct concept IDs first (needed when ConceptTopic join creates duplicates)
    # When there's a join (e.g., from topic filter), we need to get distinct Concept.id values
    # Create a subquery and explicitly select Concept.id with DISTINCT
    concept_ids_subquery = concept_query.subquery()
    # The subquery contains Concept columns, so 'id' refers to Concept.id
    concept_id_col = _concept_id_column_or_none(concept_ids_subquery)
    if concept_id_col is None:
        concept_query = select(Concept).where(False)
    else:
        matching_concept_ids = select(concept_id_col).distinct()
        concept_query = select(Concept).where(Concept.id.in_(matching_concept_ids))
    
    # Apply sorting (this may add joins for lemma sorting)
    # Now we can safely use ORDER BY without DISTINCT issues
    concept_query = apply_sorting(
        concept_query,
        request.sort_by,
        visible_language_codes,
        alphabetical_sort_language=request.alphabetical_sort_language,
    )

    # Apply pagination at database level
    offset = (request.page - 1) * request.page_size
    concept_query = concept_query.offset(offset).limit(request.page_size)
    
    # Execute query to get paginated concepts
    concepts = session.exec(concept_query).all()
    
    # Deduplicate concepts by ID (in case join created duplicates)
    seen_concept_ids = set()
    unique_concepts = []
    for concept in concepts:
        if concept.id not in seen_concept_ids:
            seen_concept_ids.add(concept.id)
            unique_concepts.append(concept)
    concepts = unique_concepts
    
    concept_ids = [c.id for c in concepts]
    
    # Calculate total_concepts_with_term (concepts with term or at least one lemma with term)
    # This is independent of search/pagination
    default_text_subquery = build_default_script_text_subquery()
    total_concepts_with_term_query = select(func.count(Concept.id)).where(
        or_(
            Concept.term.isnot(None),
            Concept.id.in_(
                select(default_text_subquery.c.concept_id)
                .distinct()
            )
        )
    )
    total_concepts_with_term = session.exec(total_concepts_with_term_query).one()
    
    # Fetch lemmas for these concepts (only visible languages)
    if visible_language_codes:
        visible_default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        lemmas_query = (
            select(Lemma)
            .join(visible_default_text_subquery, visible_default_text_subquery.c.lemma_id == Lemma.id)
            .where(
                Lemma.concept_id.in_(concept_ids),
                Lemma.language_code.in_(visible_language_codes),
            )
        )
    else:
        any_default_text_subquery = build_default_script_text_subquery()
        lemmas_query = (
            select(Lemma)
            .join(any_default_text_subquery, any_default_text_subquery.c.lemma_id == Lemma.id)
            .where(
                Lemma.concept_id.in_(concept_ids),
            )
        )
    
    lemmas = session.exec(lemmas_query).all()
    
    # Group lemmas by concept_id and language_code
    concept_lemmas_map = {}
    for lemma in lemmas:
        if lemma.concept_id not in concept_lemmas_map:
            concept_lemmas_map[lemma.concept_id] = {}
        concept_lemmas_map[lemma.concept_id][lemma.language_code] = lemma
    
    native_language_code = (
        current_user.lang_native if current_user is not None else None
    )
    grammar_tags_by_lemma_id = preload_grammar_tags_for_lemmas(
        session=session,
        lemmas=lemmas,
        native_language_code=native_language_code,
    )
    lemma_script_payloads_by_lemma_id = build_lemma_script_payloads(
        session=session,
        lemma_ids=[lemma.id for lemma in lemmas if lemma.id is not None],
    )

    grammar_breakdown_by_lemma_id = None
    if (
        current_user is not None
        and native_language_code
        and lemmas
    ):
        lemma_ids_for_gb = [lid for lid in (lemma.id for lemma in lemmas) if lid is not None]
        grammar_breakdown_by_lemma_id = batch_cached_breakdown_responses_for_dictionary(
            session,
            lemma_ids_for_gb,
            native_language_code,
        )

    # Build response items
    paired_items = build_paired_dictionary_items(
        concepts,
        concept_lemmas_map,
        visible_language_codes,
        session,
        grammar_tags_by_lemma_id,
        lemma_script_payloads_by_lemma_id,
        grammar_breakdown_by_lemma_id,
    )

    # Calculate pagination metadata
    has_next = offset + request.page_size < total
    has_previous = request.page > 1
    
    # Calculate concepts with all visible languages (only if visible_languages specified)
    concepts_with_all_visible_languages = None
    if visible_language_codes and len(visible_language_codes) > 0:
        concepts_with_all_visible_languages = calculate_concepts_with_all_visible_languages(
            session=session,
            filter_config=request.filter_config,
            visible_language_codes=visible_language_codes
        )

    # Count concepts without topic (for filter sheet "No topic" chip); only when useful
    total_concepts_without_topic = None
    if request.filter_config.user_id is not None and visible_language_codes:
        total_concepts_without_topic = count_concepts_without_topic(session, request.filter_config)

    return DictionaryResponse(
        items=paired_items,
        total=total,
        page=request.page,
        page_size=request.page_size,
        has_next=has_next,
        has_previous=has_previous,
        concepts_with_all_visible_languages=concepts_with_all_visible_languages,
        total_concepts_with_term=total_concepts_with_term,
        total_concepts_without_topic=total_concepts_without_topic
    )
