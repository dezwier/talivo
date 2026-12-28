"""
Dictionary service for querying and filtering concepts and lemmas.
"""
from typing import List, Optional

from sqlalchemy import BigInteger, cast
from sqlmodel import func, select

from app.core.exceptions import ValidationError
from app.models.models import Concept, Lemma, Topic
from app.schemas.concept import PairedDictionaryItem
from app.schemas.grammar_breakdown import GrammarBreakdownResponse
from app.schemas.lemma import LemmaWithUserDataResponse
from app.services.concept_service.pack_order import pack_sort_key_subquery
from app.services.image_service.versions import concept_image_urls
from app.services.lemma_service.response import (
    build_lemma_response as build_base_lemma_response,
)
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.lemma_service.versions import apply_versions
from app.services.pack_view import pack_links

# ============================================================================
# Request Validation Helpers
# ============================================================================

VALID_SORT_BY = frozenset([
    "alphabetical",
    "recent", "recent_asc",
    "random",
    "pack",
])


def validate_request_parameters(sort_by: str, page: int, page_size: int) -> None:
    """Validate request parameters."""
    if sort_by not in VALID_SORT_BY:
        raise ValidationError("sort_by must be one of: alphabetical, recent, recent_asc, random, pack")

    if page < 1:
        raise ValidationError("Page must be >= 1")
    if page_size < 1 or page_size > 100:
        raise ValidationError("Page size must be between 1 and 100")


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


def apply_pack_sorting(query, session, language: Optional[str] = None):
    """Course order. Vocab packs: level, pack, position. Then the cards outside any pack
    (sentences, user decks): by their date (the photo's), old to new; the undated last, by id."""
    by_date = (Concept.photo_created_at.is_(None), Concept.photo_created_at.asc(), Concept.id.asc())
    pack_order = pack_sort_key_subquery(session, language) if session is not None else None
    if pack_order is None:
        return query.order_by(*by_date)
    return (
        query
        .outerjoin(pack_order, Concept.id == pack_order.c.concept_id)
        .order_by(pack_order.c.pack_key.is_(None), pack_order.c.pack_key.asc(), *by_date)
    )


_SHUFFLE_PRIME = 2_147_483_647  # 2**31 - 1


def apply_random_sorting(query, seed: int):
    """A shuffle that stays the same for one seed, so offset pages neither repeat nor skip cards
    (ORDER BY random() drew a new order for every page). Multiplying by a seed-chosen factor
    modulo a prime permutes the ids; the id breaks ties."""
    # Mixed first: a small factor would keep small ids in order (no wrap round the prime).
    factor = 1 + (seed * 2_654_435_761 + 1_013_904_223) % (_SHUFFLE_PRIME - 1)
    position = (cast(Concept.id, BigInteger) * factor) % _SHUFFLE_PRIME
    return query.order_by(position, Concept.id)


def apply_sorting(
    query,
    sort_by: str,
    visible_language_codes: Optional[List[str]],
    alphabetical_sort_language: Optional[str] = None,
    session=None,
    random_seed: Optional[int] = None,
    pack_language: Optional[str] = None,
):
    """Apply sorting to concept query. ``pack_language``: whose pack order ``pack`` follows."""
    if sort_by == "pack":
        return apply_pack_sorting(query, session, pack_language)
    if sort_by == "recent":
        return apply_recent_sorting(query, visible_language_codes, ascending=False)
    if sort_by == "recent_asc":
        return apply_recent_sorting(query, visible_language_codes, ascending=True)
    if sort_by == "alphabetical":
        return apply_alphabetical_sorting(
            query, visible_language_codes, ascending=True, sort_language_code=alphabetical_sort_language
        )
    if sort_by == "random":
        return apply_random_sorting(query, random_seed or 0)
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
    script_texts: Optional[List[dict]] = None,
    grammar_breakdown: Optional[GrammarBreakdownResponse] = None,
) -> LemmaWithUserDataResponse:
    """Build a LemmaWithUserDataResponse from a Lemma model.

    Progress fields are intentionally omitted for cards/dictionary responses.
    """
    resolved_script_texts = script_texts or []
    base_data = build_base_lemma_response(
        lemma,
        script_texts=resolved_script_texts,
    ).model_dump()
    base_data["learning_font_size"] = _root_learning_font_size_from_script_payloads(
        resolved_script_texts
    )
    base_data["grammar_breakdown"] = grammar_breakdown
    return LemmaWithUserDataResponse(**base_data)


def build_visible_lemmas_list(
    concept_id: int,
    concept_lemmas_map: dict,
    visible_language_codes: Optional[List[str]],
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
    if visible_language_codes:
        ordered = [lang_lemmas[code] for code in visible_language_codes if lang_lemmas.get(code)]
    else:
        ordered = list(lang_lemmas.values())

    visible_lemmas_list = []
    for lemma in ordered:
        gb = (
            grammar_breakdown_by_lemma_id.get(lemma.id)
            if grammar_breakdown_by_lemma_id is not None and lemma.id is not None
            else None
        )
        response = build_lemma_response(
            lemma,
            lemma_script_payloads_by_lemma_id.get(lemma.id, []) if lemma_script_payloads_by_lemma_id else [],
            grammar_breakdown=gb,
        )
        if response.translation and response.translation.strip():
            visible_lemmas_list.append(response)
    return visible_lemmas_list


def _preload_topic_info_for_concepts(
    session,
    concept_ids: List[int],
    pack_language: Optional[str] = None,
) -> dict:
    """Bulk-load topic info for many concepts. Returns concept_id -> (topic_name, topic_ids, topic_description, topic_icon, topics_list).
    With ``pack_language``, the vocab packs as that language orders them (pack_view.py)."""
    if not concept_ids:
        return {}
    links = pack_links(pack_language)
    concept_topics = session.exec(
        select(links.c.concept_id, links.c.topic_id).where(links.c.concept_id.in_(concept_ids))
    ).all()
    # concept_id -> list of topic_id (preserve order per concept)
    concept_to_topic_ids: dict = {}
    all_topic_ids = []
    for cid, tid in concept_topics:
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
    lemma_script_payloads_by_lemma_id: Optional[dict[int, List[dict]]] = None,
    grammar_breakdown_by_lemma_id: Optional[dict[int, GrammarBreakdownResponse]] = None,
    image_order: Optional[List[str]] = None,
    text_order: Optional[List[str]] = None,
    pack_language: Optional[str] = None,
) -> List[PairedDictionaryItem]:
    """Build list of PairedDictionaryItem from concepts and lemmas.

    Args:
        concepts: List of Concept objects
        concept_lemmas_map: Map of concept_id -> {language_code -> Lemma}
        visible_language_codes: List of visible language codes
        session: Database session
        image_order: The image models to look in (ai_model_service.model_order); None: newest.
        text_order: The user's text models: lemmas show that model's version (None: newest).
        Progress is intentionally not loaded for dictionary cards.
    """
    concept_ids = [c.id for c in concepts]
    topic_info_by_concept = _preload_topic_info_for_concepts(session, concept_ids, pack_language)
    image_url_by_concept = concept_image_urls(session, concept_ids, image_order)
    lemmas_by_concept = {
        concept.id: build_visible_lemmas_list(
            concept.id,
            concept_lemmas_map,
            visible_language_codes,
            lemma_script_payloads_by_lemma_id,
            grammar_breakdown_by_lemma_id,
        )
        for concept in concepts
    }
    apply_versions(session, [r for rows in lemmas_by_concept.values() for r in rows], text_order)
    paired_items = []
    for concept in concepts:
        visible_lemmas_list = lemmas_by_concept[concept.id]

        source_lemma_response = visible_lemmas_list[0] if len(visible_lemmas_list) > 0 else None
        target_lemma_response = visible_lemmas_list[1] if len(visible_lemmas_list) > 1 else None

        topic_name, topic_ids, topic_description, topic_icon, topics_list = topic_info_by_concept.get(
            concept.id, (None, [], None, None, [])
        )

        paired_items.append(
            PairedDictionaryItem(
                concept_id=concept.id,
                user_id=concept.user_id,
                lemmas=visible_lemmas_list,
                source_lemma=source_lemma_response,
                target_lemma=target_lemma_response,
                image_url=image_url_by_concept.get(concept.id),
                concept_term=concept.term if concept.term and concept.term.strip() else None,
                concept_description=concept.description if concept.description and concept.description.strip() else None,
                concept_attribution=concept.attribution if concept.attribution and concept.attribution.strip() else None,
                photo_created_at=concept.photo_created_at,
                topic_name=topic_name,
                topic_ids=topic_ids,
                topic_description=topic_description,
                topic_icon=topic_icon,
                topics=topics_list,
                word_type=(concept.word_type.strip() if concept.word_type and concept.word_type.strip() else None),
                kind=concept.kind,
            )
        )

    return paired_items
