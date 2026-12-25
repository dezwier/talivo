"""
Dictionary endpoints for retrieving paired dictionary items.
"""
from collections import defaultdict
from datetime import date

from fastapi import APIRouter, Depends
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.security import get_current_user_optional
from app.models.models import Concept, Lemma, User
from app.schemas.concept import DictionaryResponse
from app.schemas.filter import (
    DictionaryFacetCountsRequest,
    DictionaryFacetCountsResponse,
    DictionaryFilterRequest,
    TopicCountsRequest,
    TopicCountsResponse,
)
from app.services.ai_model_service import model_order
from app.services.dictionary_service import (
    apply_sorting,
    build_paired_dictionary_items,
    validate_request_parameters,
)
from app.services.filter_service.identity import effective_user_id, resolve_filter_identity
from app.services.filter_service.queries import (
    build_filtered_query,
    count_concepts_per_topic,
    count_concepts_without_topic,
    count_filtered_concepts,
    get_visible_language_codes,
)
from app.services.lemma_service.script import build_default_script_text_subquery, build_lemma_script_payloads

router = APIRouter(prefix="/dictionary", tags=["dictionary"])


def _concept_id_column_or_none(subquery):
    """Best-effort lookup for concept id column on a subquery."""
    for key in ("id", "concept_id"):
        col = subquery.c.get(key)
        if col is not None:
            return col
    return None


def _random_seed(request: DictionaryFilterRequest, current_user: User | None) -> int:
    """The app's seed for this list; else one per user and day (older apps send none)."""
    if request.random_seed is not None:
        return request.random_seed
    return (current_user.id if current_user else 0) * 1_000 + date.today().toordinal()


@router.post("/topic-counts", response_model=TopicCountsResponse)
def get_topic_counts(
    request: TopicCountsRequest,
    current_user: User | None = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """
    Return concept count per topic in one request. Replaces N calls to GET dictionary with page_size=1.
    Each item can have topic_id and optional user_id (e.g. topic creator) for visibility.
    """
    if not request.visible_language_codes:
        return TopicCountsResponse(counts={})
    grouped: dict[int | None, list[int]] = defaultdict(list)
    for item in request.items:
        user_id = effective_user_id(session, item.user_id, str(item.topic_id), current_user)
        grouped[user_id].append(item.topic_id)
    counts: dict[str, int] = {}
    for user_id, topic_ids in grouped.items():
        part = count_concepts_per_topic(
            session,
            topic_ids=topic_ids,
            user_id=user_id,
            visible_language_codes=request.visible_language_codes,
            learning_language=current_user.lang_learning if current_user is not None else None,
        )
        for topic_id, total in part.items():
            counts[str(topic_id)] = total
    return TopicCountsResponse(counts=counts)


@router.post("/facet-counts", response_model=DictionaryFacetCountsResponse)
def get_dictionary_facet_counts(
    request: DictionaryFacetCountsRequest,
    current_user: User | None = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """Cheap without-topic count for the filter sheet (the caller's own cards). Does not load cards."""
    filter_config = request.filter_config
    visible_language_codes = get_visible_language_codes(filter_config)
    total_concepts_without_topic = None
    if current_user is not None and filter_config.user_id == current_user.id and visible_language_codes:
        total_concepts_without_topic = count_concepts_without_topic(session, filter_config)
    return DictionaryFacetCountsResponse(
        total_concepts_without_topic=total_concepts_without_topic
    )


@router.post("", response_model=DictionaryResponse)
def get_dictionary(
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
    request.filter_config = resolve_filter_identity(session, request.filter_config, current_user)

    # Get visible language codes for later use
    visible_language_codes = get_visible_language_codes(request.filter_config)

    # Build filtered query using FilterConfig
    concept_query = build_filtered_query(request.filter_config)

    # Get distinct concept IDs first (needed when ConceptTopic join creates duplicates)
    concept_ids_subquery = concept_query.subquery()
    concept_id_col = _concept_id_column_or_none(concept_ids_subquery)
    if concept_id_col is None:
        concept_query = select(Concept).where(False)
    else:
        matching_concept_ids = select(concept_id_col).distinct()
        concept_query = select(Concept).where(Concept.id.in_(matching_concept_ids))

    # Apply sorting (this may add joins for lemma sorting)
    concept_query = apply_sorting(
        concept_query,
        request.sort_by,
        visible_language_codes,
        alphabetical_sort_language=request.alphabetical_sort_language,
        session=session,
        random_seed=_random_seed(request, current_user),
        pack_language=request.filter_config.learning_language,
    )

    # Paginate with page_size+1 so has_next does not need a full-catalog COUNT.
    offset = (request.page - 1) * request.page_size
    concept_query = concept_query.offset(offset).limit(request.page_size + 1)

    concepts = session.exec(concept_query).all()

    seen_concept_ids = set()
    unique_concepts = []
    for concept in concepts:
        if concept.id not in seen_concept_ids:
            seen_concept_ids.add(concept.id)
            unique_concepts.append(concept)
    has_next = len(unique_concepts) > request.page_size
    concepts = unique_concepts[: request.page_size]
    if request.include_total_count:
        total = count_filtered_concepts(session, request.filter_config)
    else:
        total = offset + len(concepts) + (1 if has_next else 0)

    concept_ids = [c.id for c in concepts]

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

    lemma_script_payloads_by_lemma_id = build_lemma_script_payloads(
        session=session,
        lemma_ids=[lemma.id for lemma in lemmas if lemma.id is not None],
    )

    # List pages do not embed grammar breakdowns; card-open fetches them.
    paired_items = build_paired_dictionary_items(
        concepts,
        concept_lemmas_map,
        visible_language_codes,
        session,
        lemma_script_payloads_by_lemma_id,
        None,
        image_order=model_order("image"),
        text_order=model_order("text"),
        pack_language=request.filter_config.learning_language,
    )

    has_previous = request.page > 1

    # Full-catalog facet counts are expensive and unused on list pages.
    # The filter sheet uses POST /dictionary/facet-counts instead.
    total_concepts_without_topic = None
    if (
        request.include_facet_counts
        and current_user is not None
        and request.filter_config.user_id == current_user.id
        and visible_language_codes
    ):
        total_concepts_without_topic = count_concepts_without_topic(
            session, request.filter_config
        )

    return DictionaryResponse(
        items=paired_items,
        total=total,
        page=request.page,
        page_size=request.page_size,
        has_next=has_next,
        has_previous=has_previous,
        concepts_with_all_visible_languages=None,
        total_concepts_with_term=None,
        total_concepts_without_topic=total_concepts_without_topic
    )
