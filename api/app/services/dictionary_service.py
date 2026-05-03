"""
Dictionary service for querying and filtering concepts and lemmas.
"""
from fastapi import HTTPException, status
from sqlmodel import select, func
from typing import Optional, List
from app.models.models import Concept, Lemma, Topic
from app.models.concept_topic import ConceptTopic
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.grammar_article import GrammarArticle
from app.schemas.grammar_breakdown import GrammarBreakdownResponse
from app.schemas.lemma import (
    LemmaWithUserDataResponse,
    LemmaGrammarTagResponse,
    LemmaWordData,
)
from app.schemas.concept import PairedDictionaryItem
from app.utils.text_utils import ensure_capitalized
from app.services.filter_service import build_filtered_query
from app.schemas.filter import FilterConfig
from app.services.image_service import get_concept_image_url
from app.services.lemma_script_service import build_default_script_text_subquery


# ============================================================================
# Request Validation Helpers
# ============================================================================

VALID_SORT_BY = frozenset([
    "alphabetical", "alphabetical_desc",
    "recent", "recent_asc",
    "topic", "topic_desc",
    "random",
])


def validate_request_parameters(sort_by: str, page: int, page_size: int) -> None:
    """Validate request parameters."""
    if sort_by not in VALID_SORT_BY:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="sort_by must be one of: alphabetical, alphabetical_desc, recent, recent_asc, topic, topic_desc, random"
        )
    
    if page < 1:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Page must be >= 1"
        )
    if page_size < 1 or page_size > 100:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Page size must be between 1 and 100"
        )


# ============================================================================
# Sorting Helpers
# ============================================================================

def apply_recent_sorting(query, visible_language_codes: Optional[List[str]], ascending: bool = False):
    """Apply recent sorting by latest activity (max of created_at / updated_at per lemma and concept).

    ascending=False = newest first, ascending=True = oldest first.
    """
    # Per-row "last activity": edits bump sort even when created_at is unchanged.
    concept_activity = func.greatest(Concept.created_at, Concept.updated_at)

    if visible_language_codes:
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        lemma_activity = func.greatest(Lemma.created_at, Lemma.updated_at)
        lemma_time_subquery = (
            select(
                Lemma.concept_id,
                func.max(lemma_activity).label('max_lemma_time'),
            )
            .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
            .where(
                Lemma.language_code.in_(visible_language_codes),
            )
            .group_by(Lemma.concept_id)
            .subquery()
        )
        # Newest activity across visible lemmas, or concept-only; also consider concept updates
        # when lemmas exist (e.g. metadata / image change without lemma edits).
        order_col = func.greatest(
            func.coalesce(lemma_time_subquery.c.max_lemma_time, concept_activity),
            concept_activity,
        )
        return (
            query
            .outerjoin(lemma_time_subquery, Concept.id == lemma_time_subquery.c.concept_id)
            .order_by(
                order_col.asc() if ascending else order_col.desc(),
                Concept.id.asc(),
            )
        )
    else:
        return query.order_by(
            concept_activity.asc() if ascending else concept_activity.desc(),
            Concept.id.asc(),
        )


def _resolve_lemma_language_for_sort(
    visible_language_codes: List[str],
    sort_language_code: Optional[str],
) -> str:
    """Pick lemma language for ordering: explicit [alphabetical_sort_language] if it is visible, else first visible."""
    if sort_language_code and str(sort_language_code).strip():
        want = str(sort_language_code).strip().lower()
        for code in visible_language_codes:
            if code.lower() == want:
                return want
    return visible_language_codes[0].lower()


def apply_alphabetical_sorting(
    query,
    visible_language_codes: Optional[List[str]],
    ascending: bool = True,
    sort_language_code: Optional[str] = None,
):
    """Apply alphabetical sorting.

    Uses [sort_language_code] when it matches a visible language; otherwise the first visible language.
    If no visible languages are specified, falls back to Concept.term.
    ascending=True = A-Z, ascending=False = Z-A.
    """
    if visible_language_codes and len(visible_language_codes) > 0:
        first_lang = _resolve_lemma_language_for_sort(visible_language_codes, sort_language_code)
        default_text_subquery = build_default_script_text_subquery([first_lang])
        lemma_sort_subquery = (
            select(
                default_text_subquery.c.concept_id,
                func.min(default_text_subquery.c.lemma_id).label('min_lemma_id')
            )
            .where(
                default_text_subquery.c.language_code == first_lang,
            )
            .group_by(default_text_subquery.c.concept_id)
            .subquery()
        )
        lemma_default_text_alias = default_text_subquery.alias("lemma_default_text_alias")
        order_col = func.coalesce(
            func.lower(lemma_default_text_alias.c.default_text),
            func.lower(Concept.term)
        )
        return (
            query
            .outerjoin(lemma_sort_subquery, Concept.id == lemma_sort_subquery.c.concept_id)
            .outerjoin(
                lemma_default_text_alias,
                (lemma_default_text_alias.c.lemma_id == lemma_sort_subquery.c.min_lemma_id)
            )
            .order_by(
                order_col.asc() if ascending else order_col.desc(),
                Concept.id.asc(),
            )
        )
    else:
        # No visible languages specified - fallback to concept.term
        order_col = func.lower(Concept.term)
        return query.order_by(
            order_col.asc() if ascending else order_col.desc(),
            Concept.id.asc(),
        )


def apply_topic_sorting(
    query,
    visible_language_codes: Optional[List[str]],
    ascending: bool = True,
    sort_language_code: Optional[str] = None,
):
    """Apply topic-island sorting: by topic name (min of topic names when concept has multiple),
    then by lemma term within topic. Concepts with no topics use empty string and sort at start (asc) or end (desc).
    """
    # Subquery: per concept, min topic name (deterministic grouping for multi-topic concepts)
    min_topic_subq = (
        select(
            ConceptTopic.concept_id,
            func.min(Topic.name).label("min_topic_name"),
        )
        .select_from(ConceptTopic)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .group_by(ConceptTopic.concept_id)
        .subquery()
    )
    query = query.outerjoin(min_topic_subq, Concept.id == min_topic_subq.c.concept_id)
    order_topic = func.coalesce(min_topic_subq.c.min_topic_name, "")

    if visible_language_codes and len(visible_language_codes) > 0:
        first_lang = _resolve_lemma_language_for_sort(visible_language_codes, sort_language_code)
        default_text_subquery = build_default_script_text_subquery([first_lang])
        lemma_sort_subquery = (
            select(
                default_text_subquery.c.concept_id,
                func.min(default_text_subquery.c.lemma_id).label("min_lemma_id"),
            )
            .where(
                default_text_subquery.c.language_code == first_lang,
            )
            .group_by(default_text_subquery.c.concept_id)
            .subquery()
        )
        lemma_default_text_alias = default_text_subquery.alias("lemma_default_text_alias")
        query = query.outerjoin(
            lemma_sort_subquery, Concept.id == lemma_sort_subquery.c.concept_id
        ).outerjoin(
            lemma_default_text_alias,
            lemma_default_text_alias.c.lemma_id == lemma_sort_subquery.c.min_lemma_id,
        )
        order_lemma = func.coalesce(
            func.lower(lemma_default_text_alias.c.default_text), func.lower(Concept.term)
        )
    else:
        order_lemma = func.lower(Concept.term)

    return query.order_by(
        order_topic.asc() if ascending else order_topic.desc(),
        order_lemma.asc() if ascending else order_lemma.desc(),
        Concept.id.asc(),
    )


def apply_sorting(
    query,
    sort_by: str,
    visible_language_codes: Optional[List[str]],
    alphabetical_sort_language: Optional[str] = None,
):
    """Apply sorting to concept query."""
    if sort_by == "recent":
        return apply_recent_sorting(query, visible_language_codes, ascending=False)
    if sort_by == "recent_asc":
        return apply_recent_sorting(query, visible_language_codes, ascending=True)
    if sort_by == "alphabetical":
        return apply_alphabetical_sorting(
            query, visible_language_codes, ascending=True, sort_language_code=alphabetical_sort_language
        )
    if sort_by == "alphabetical_desc":
        return apply_alphabetical_sorting(
            query, visible_language_codes, ascending=False, sort_language_code=alphabetical_sort_language
        )
    if sort_by == "topic":
        return apply_topic_sorting(
            query, visible_language_codes, ascending=True, sort_language_code=alphabetical_sort_language
        )
    if sort_by == "topic_desc":
        return apply_topic_sorting(
            query, visible_language_codes, ascending=False, sort_language_code=alphabetical_sort_language
        )
    if sort_by == "random":
        return query.order_by(func.random())
    # Default: alphabetical
    return apply_alphabetical_sorting(
        query, visible_language_codes, ascending=True, sort_language_code=alphabetical_sort_language
    )


# ============================================================================
# Response Building Helpers
# ============================================================================


def _root_learning_font_size_from_script_payloads(rows: list[dict]) -> Optional[float]:
    """Default script row's learning_font_size for slim clients / synthetic script rows."""
    if not rows:
        return None
    for row in rows:
        if row.get("is_default") is True:
            raw = row.get("learning_font_size")
            return float(raw) if raw is not None else None
    raw = rows[0].get("learning_font_size")
    return float(raw) if raw is not None else None


def build_lemma_response(
    lemma: Lemma,
    grammar_tags: Optional[List[LemmaGrammarTagResponse]] = None,
    script_texts: Optional[List[dict]] = None,
    grammar_breakdown: Optional[GrammarBreakdownResponse] = None,
) -> LemmaWithUserDataResponse:
    """Build a LemmaWithUserDataResponse from a Lemma model.
    
    Progress fields are intentionally omitted for cards/dictionary responses.
    """
    resolved_script_texts = script_texts or []
    default_text = ""
    for row in resolved_script_texts:
        if row.get("is_default") is True:
            default_text = str(row.get("text") or "").strip()
            break
    if not default_text and resolved_script_texts:
        default_text = str(resolved_script_texts[0].get("text") or "").strip()

    base_data = {
        "id": lemma.id,
        "concept_id": lemma.concept_id,
        "language_code": lemma.language_code,
        "translation": ensure_capitalized(default_text) if default_text else "",
        "script_texts": resolved_script_texts,
        "learning_font_size": _root_learning_font_size_from_script_payloads(
            resolved_script_texts
        ),
        "description": lemma.description,
        "ipa": lemma.ipa,
        "notes": lemma.notes,
        "entry_kind": lemma.entry_kind,
        "lemma_word": (
            LemmaWordData(
                pos=lemma.word_features.pos,
                gender=lemma.word_features.gender,
                article=lemma.word_features.article,
                example_sentence=lemma.word_features.example_sentence,
            )
            if lemma.word_features is not None
            else None
        ),
        "grammar_tags": grammar_tags or [],
        "grammar_breakdown": grammar_breakdown,
    }
    return LemmaWithUserDataResponse(**base_data)


def build_visible_lemmas_list(
    concept_id: int,
    concept_lemmas_map: dict,
    visible_language_codes: Optional[List[str]],
    grammar_tags_by_lemma_id: Optional[dict[int, List[LemmaGrammarTagResponse]]] = None,
    lemma_script_payloads_by_lemma_id: Optional[dict[int, List[dict]]] = None,
    grammar_breakdown_by_lemma_id: Optional[dict[int, GrammarBreakdownResponse]] = None,
) -> List[LemmaWithUserDataResponse]:
    """Build list of lemmas for visible languages only (in order).
    
    Args:
        concept_id: The concept ID
        concept_lemmas_map: Map of concept_id -> {language_code -> Lemma}
        visible_language_codes: List of visible language codes
        No progress map is used; cards remain progress-independent.
    """
    lang_lemmas = concept_lemmas_map.get(concept_id, {})
    visible_lemmas_list = []
    
    if visible_language_codes:
        for lang_code in visible_language_codes:
            lemma = lang_lemmas.get(lang_code)
            if not lemma:
                continue
            gb = (
                grammar_breakdown_by_lemma_id.get(lemma.id)
                if grammar_breakdown_by_lemma_id is not None
                and lemma.id is not None
                else None
            )
            response = build_lemma_response(
                lemma,
                grammar_tags_by_lemma_id.get(lemma.id, [])
                if grammar_tags_by_lemma_id
                else [],
                lemma_script_payloads_by_lemma_id.get(lemma.id, [])
                if lemma_script_payloads_by_lemma_id
                else [],
                grammar_breakdown=gb,
            )
            if response.translation and response.translation.strip():
                visible_lemmas_list.append(response)
    else:
        for lemma in lang_lemmas.values():
            gb = (
                grammar_breakdown_by_lemma_id.get(lemma.id)
                if grammar_breakdown_by_lemma_id is not None
                and lemma.id is not None
                else None
            )
            response = build_lemma_response(
                lemma,
                grammar_tags_by_lemma_id.get(lemma.id, [])
                if grammar_tags_by_lemma_id
                else [],
                lemma_script_payloads_by_lemma_id.get(lemma.id, [])
                if lemma_script_payloads_by_lemma_id
                else [],
                grammar_breakdown=gb,
            )
            if response.translation and response.translation.strip():
                visible_lemmas_list.append(response)
    
    return visible_lemmas_list


def fetch_cefr_by_grammar_catalog_ids(
    session,
    catalog_ids: List[int],
) -> dict[int, str]:
    """Map grammar_catalog.id -> CEFR label (e.g. B1) for tag badge coloring."""
    if not catalog_ids:
        return {}
    rows = session.exec(
        select(GrammarCatalog.id, GrammarCatalog.cefr).where(
            GrammarCatalog.id.in_(catalog_ids)  # type: ignore[arg-type]
        )
    ).all()
    out: dict[int, str] = {}
    for row in rows:
        gid = row.id
        if gid is None:
            continue
        out[int(gid)] = str(row.cefr or "").strip()
    return out


def preload_grammar_tags_for_lemmas(
    session,
    lemmas: List[Lemma],
    native_language_code: Optional[str],
) -> dict[int, List[LemmaGrammarTagResponse]]:
    """Bulk load grammar tags for a list of lemmas localized by native language."""
    native_code = (native_language_code or "").strip().lower()
    lemma_ids = [lemma.id for lemma in lemmas]
    if not native_code or not lemma_ids:
        return {}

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
    if not tag_rows:
        return {}

    catalog_ids = sorted(
        {
            int(row.grammar_catalog_id)
            for row in tag_rows
            if row.grammar_catalog_id is not None
        }
    )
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

    cefr_by_catalog_id = fetch_cefr_by_grammar_catalog_ids(session, catalog_ids)

    grammar_tags_by_lemma_id: dict[int, List[LemmaGrammarTagResponse]] = {}
    for row in tag_rows:
        grammar_catalog_id = int(row.grammar_catalog_id)
        title = article_title_by_catalog_id.get(grammar_catalog_id, "").strip()
        if not title:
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
    return grammar_tags_by_lemma_id


def get_topic_info(concept: Concept, session) -> tuple[Optional[str], List[int], Optional[str], Optional[str], List[dict]]:
    """Get topic information from concept safely.
    
    Returns:
        tuple: (topic_name, topic_ids, topic_description, topic_icon, topics_list)
        - topic_name: First topic name (for backward compatibility)
        - topic_ids: List of all topic IDs
        - topic_description: First topic description (for backward compatibility)
        - topic_icon: First topic icon (for backward compatibility)
        - topics_list: List of dicts with id, name, icon for all topics
    """
    topic_name = None
    topic_ids = []
    topic_description = None
    topic_icon = None
    topics_list = []
    
    # Get topics from ConceptTopic junction table
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
    ).all()
    
    if concept_topics:
        topic_ids = [ct.topic_id for ct in concept_topics]
        
        # Load all topics in a single query to avoid N+1
        topics = session.exec(
            select(Topic).where(Topic.id.in_(topic_ids))
        ).all()
        
        # Build topics_list from loaded topics
        topic_dict = {topic.id: topic for topic in topics}
        for topic_id in topic_ids:
            topic = topic_dict.get(topic_id)
            if topic:
                topics_list.append({
                    'id': topic.id,
                    'name': topic.name,
                    'icon': topic.icon,
                })
        
        # Get first topic for backward compatibility (topic_id, topic_name, etc.)
        if topics_list:
            first_topic = topics_list[0]
            topic_name = first_topic['name']
            topic_description = None  # Not used in first topic, but kept for compatibility
            topic_icon = first_topic['icon']
    
    return topic_name, topic_ids, topic_description, topic_icon, topics_list


def _preload_topic_info_for_concepts(
    session,
    concept_ids: List[int],
) -> dict:
    """Bulk-load topic info for many concepts. Returns concept_id -> (topic_name, topic_ids, topic_description, topic_icon, topics_list)."""
    if not concept_ids:
        return {}
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id.in_(concept_ids))
    ).all()
    # concept_id -> list of topic_id (preserve order per concept)
    concept_to_topic_ids: dict = {}
    all_topic_ids = []
    for ct in concept_topics:
        cid, tid = ct.concept_id, ct.topic_id
        if cid not in concept_to_topic_ids:
            concept_to_topic_ids[cid] = []
        concept_to_topic_ids[cid].append(tid)
        all_topic_ids.append(tid)
    all_topic_ids = list(dict.fromkeys(all_topic_ids))
    topics = session.exec(select(Topic).where(Topic.id.in_(all_topic_ids))).all()
    topic_by_id = {t.id: t for t in topics}
    result = {}
    for cid in concept_ids:
        topic_ids = concept_to_topic_ids.get(cid, [])
        topics_list = []
        for tid in topic_ids:
            t = topic_by_id.get(tid)
            if t:
                topics_list.append({'id': t.id, 'name': t.name, 'icon': t.icon})
        topic_name = topics_list[0]['name'] if topics_list else None
        topic_icon = topics_list[0]['icon'] if topics_list else None
        result[cid] = (topic_name, topic_ids, None, topic_icon, topics_list)
    return result


def build_paired_dictionary_items(
    concepts: List[Concept],
    concept_lemmas_map: dict,
    visible_language_codes: Optional[List[str]],
    session,
    grammar_tags_by_lemma_id: Optional[dict[int, List[LemmaGrammarTagResponse]]] = None,
    lemma_script_payloads_by_lemma_id: Optional[dict[int, List[dict]]] = None,
    grammar_breakdown_by_lemma_id: Optional[dict[int, GrammarBreakdownResponse]] = None,
) -> List[PairedDictionaryItem]:
    """Build list of PairedDictionaryItem from concepts and lemmas.
    
    Args:
        concepts: List of Concept objects
        concept_lemmas_map: Map of concept_id -> {language_code -> Lemma}
        visible_language_codes: List of visible language codes
        session: Database session
        Progress is intentionally not loaded for dictionary cards.
    """
    concept_ids = [c.id for c in concepts]
    topic_info_by_concept = _preload_topic_info_for_concepts(session, concept_ids)
    paired_items = []
    for concept in concepts:
        visible_lemmas_list = build_visible_lemmas_list(
            concept.id,
            concept_lemmas_map,
            visible_language_codes,
            grammar_tags_by_lemma_id,
            lemma_script_payloads_by_lemma_id,
            grammar_breakdown_by_lemma_id,
        )
        
        source_lemma_response = visible_lemmas_list[0] if len(visible_lemmas_list) > 0 else None
        target_lemma_response = visible_lemmas_list[1] if len(visible_lemmas_list) > 1 else None
        
        topic_name, topic_ids, topic_description, topic_icon, topics_list = topic_info_by_concept.get(
            concept.id, (None, [], None, None, [])
        )
        # Get first topic_id for backward compatibility
        topic_id = topic_ids[0] if topic_ids else None
        
        paired_items.append(
            PairedDictionaryItem(
                concept_id=concept.id,
                user_id=concept.user_id,
                lemmas=visible_lemmas_list,
                source_lemma=source_lemma_response,
                target_lemma=target_lemma_response,
                image_url=get_concept_image_url(concept.id),
                concept_term=concept.term if concept.term and concept.term.strip() else None,
                concept_description=concept.description if concept.description and concept.description.strip() else None,
                concept_attribution=concept.attribution if concept.attribution and concept.attribution.strip() else None,
                photo_created_at=concept.photo_created_at,
                topic_name=topic_name,
                topic_ids=topic_ids,
                topic_description=topic_description,
                topic_icon=topic_icon,
                topics=topics_list,
            )
        )
    
    return paired_items


def calculate_concepts_with_all_visible_languages(
    session,
    filter_config: FilterConfig,
    visible_language_codes: List[str]
) -> int:
    """Calculate count of concepts that have lemmas for all visible languages.
    
    Args:
        session: Database session
        filter_config: FilterConfig object with filter parameters
        visible_language_codes: List of visible language codes
        
    Returns:
        Count of concepts that have lemmas for all visible languages
    """
    # Build the same filtered concept query as the main query (without pagination/sorting)
    filtered_concept_query = build_filtered_query(filter_config)
    
    # Now filter to concepts that have lemmas for all visible languages
    # Get concept IDs from the filtered query
    filtered_concept_ids_subquery = filtered_concept_query.subquery()
    
    # Find concepts that have lemmas for all visible languages
    default_text_subquery = build_default_script_text_subquery(visible_language_codes)
    lemma_count_subquery = (
        select(default_text_subquery.c.concept_id)
        .where(
            default_text_subquery.c.concept_id.in_(select(filtered_concept_ids_subquery.c.id)),
            default_text_subquery.c.language_code.in_(visible_language_codes),
        )
        .group_by(default_text_subquery.c.concept_id)
        .having(func.count(func.distinct(default_text_subquery.c.language_code)) == len(visible_language_codes))
        .subquery()
    )
    
    return session.exec(
        select(func.count()).select_from(lemma_count_subquery)
    ).one()

