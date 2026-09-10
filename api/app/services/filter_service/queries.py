"""Filter service for applying concept filters to SQL queries."""
from sqlmodel import select, func, or_
from sqlalchemy import and_
from typing import Optional, List
from datetime import datetime
from app.models.enums import TopicWordType
from app.models.models import Concept, Lemma, ConceptTopic, Topic
from app.models.user_lemma_script import UserLemmaScript
from app.schemas.filter import FilterConfig
from app.services.filter_service.parsing import (
    parse_filter_config,
)
from app.services.filter_service.visibility import (
    apply_user_id_filter,
    concept_dictionary_visible_for_user,
)
from app.services.image_service.service import get_concept_ids_with_images
from app.services.audio_service import get_lemma_ids_with_audio
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.object_storage import object_storage_enabled
from app.services.platform_config import get_leitner_graduation_bin


# ============================================================================
# Query Filter Building Helpers
# ============================================================================

def apply_topic_filter(
    query,
    topic_id_list: Optional[List[int]],
    include_without_topic: bool,
    available_topic_id_list: Optional[List[int]] = None,
):
    """Apply topic filter to concept query.

    - topic_id_list None: no topic filter (show all).
    - topic_id_list []: no topics selected; if include_without_topic → only concepts
      without topic, else → only concepts with at least one topic.
    - topic_id_list [1,2,3]: concepts in those topics; if include_without_topic also
      include concepts without topic.
    - available_topic_id_list: when set with a non-empty topic_id_list, also include
      concepts that are not in any of those available decks (unknown/orphaned topics).
    """
    concepts_with_any_topic = select(ConceptTopic.concept_id).distinct()
    if topic_id_list is not None and len(topic_id_list) == 0:
        # Explicit empty: only no-topic or only with-topic
        if include_without_topic:
            return query.where(Concept.id.not_in(concepts_with_any_topic))
        return query.where(Concept.id.in_(concepts_with_any_topic))
    if topic_id_list is not None and len(topic_id_list) > 0:
        topic_subquery = (
            select(ConceptTopic.concept_id)
            .where(ConceptTopic.topic_id.in_(topic_id_list))
            .distinct()
        )
        in_selected = Concept.id.in_(topic_subquery)
        if available_topic_id_list:
            concepts_in_available = (
                select(ConceptTopic.concept_id)
                .where(ConceptTopic.topic_id.in_(available_topic_id_list))
                .distinct()
            )
            if include_without_topic:
                return query.where(
                    or_(
                        in_selected,
                        Concept.id.not_in(concepts_in_available),
                    )
                )
            return query.where(
                or_(
                    in_selected,
                    and_(
                        Concept.id.in_(concepts_with_any_topic),
                        Concept.id.not_in(concepts_in_available),
                    ),
                )
            )
        if include_without_topic:
            # Those topics OR no topic
            return query.where(
                or_(
                    in_selected,
                    Concept.id.not_in(concepts_with_any_topic),
                )
            )
        return query.where(in_selected)
    # topic_id_list is None: no topic filter (show all)
    return query


def count_concepts_without_topic(session, filter_config: FilterConfig) -> int:
    """Count concepts that have no topic (for current user / visible languages).
    Uses minimal filters: user_id and optional visible_language_codes.
    """
    parsed = parse_filter_config(filter_config)
    query = select(Concept)
    query = apply_user_id_filter(
        query,
        parsed["user_id"],
        only_own_concepts=bool(parsed.get("only_own_concepts")),
    )
    concepts_with_any_topic = select(ConceptTopic.concept_id).distinct()
    query = query.where(Concept.id.not_in(concepts_with_any_topic))
    visible = parsed.get("visible_language_codes") or []
    if visible:
        concepts_with_lemma_in_langs = (
            select(Lemma.concept_id)
            .where(Lemma.language_code.in_(visible))
            .distinct()
        )
        query = query.where(Concept.id.in_(concepts_with_lemma_in_langs))
    subquery = query.subquery()
    count_result = session.exec(select(func.count()).select_from(subquery)).one()
    return count_result or 0


def apply_has_images_filter(query, has_images: Optional[int]):
    """Apply has_images filter (Postgres mtime when R2 is on, else disk glob)."""
    if has_images is None:
        return query
    if object_storage_enabled():
        if has_images == 1:
            return query.where(Concept.image_mtime.isnot(None))
        if has_images == 0:
            return query.where(Concept.image_mtime.is_(None))
        return query
    ids_with_images = get_concept_ids_with_images()
    if has_images == 1:
        return query.where(Concept.id.in_(ids_with_images))
    elif has_images == 0:
        return query.where(~Concept.id.in_(ids_with_images))
    return query


def build_audio_lemma_subquery(visible_language_codes: List[str], lemma_ids_with_audio: set):
    """Build subquery to find concepts with audio for all visible languages."""
    if not lemma_ids_with_audio:
        # No lemmas have audio files; subquery returns no concept_id
        return select(Lemma.concept_id).where(Lemma.id.in_([])).subquery()
    return (
        select(Lemma.concept_id)
        .where(
            Lemma.language_code.in_(visible_language_codes),
            Lemma.id.in_(lemma_ids_with_audio)
        )
        .group_by(Lemma.concept_id)
        .having(func.count(func.distinct(Lemma.language_code)) == len(visible_language_codes))
        .subquery()
    )


def apply_has_audio_filter(query, has_audio: Optional[int], visible_language_codes: Optional[List[str]]):
    """Apply has_audio filter (Postgres mtime when R2 is on, else disk glob)."""
    if has_audio is None:
        return query

    if object_storage_enabled():
        if visible_language_codes and len(visible_language_codes) > 0:
            audio_lemma_subquery = (
                select(Lemma.concept_id)
                .where(
                    Lemma.language_code.in_(visible_language_codes),
                    Lemma.audio_mtime.isnot(None),
                )
                .group_by(Lemma.concept_id)
                .having(
                    func.count(func.distinct(Lemma.language_code))
                    == len(visible_language_codes)
                )
            )
        else:
            audio_lemma_subquery = (
                select(Lemma.concept_id).where(Lemma.audio_mtime.isnot(None)).distinct()
            )
        if has_audio == 1:
            return query.where(Concept.id.in_(audio_lemma_subquery))
        if has_audio == 0:
            return query.where(~Concept.id.in_(audio_lemma_subquery))
        return query

    lemma_ids_with_audio = get_lemma_ids_with_audio()

    if visible_language_codes and len(visible_language_codes) > 0:
        audio_lemma_subquery = build_audio_lemma_subquery(visible_language_codes, lemma_ids_with_audio)
        if has_audio == 1:
            return query.where(Concept.id.in_(select(audio_lemma_subquery.c.concept_id)))
        elif has_audio == 0:
            return query.where(~Concept.id.in_(select(audio_lemma_subquery.c.concept_id)))
    else:
        if not lemma_ids_with_audio:
            # No lemmas have audio; "with audio" = none, "without audio" = all
            if has_audio == 1:
                return query.where(False)
            elif has_audio == 0:
                return query
        else:
            audio_lemma_subquery = (
                select(Lemma.concept_id).where(Lemma.id.in_(lemma_ids_with_audio)).distinct().subquery()
            )
            if has_audio == 1:
                return query.where(Concept.id.in_(select(audio_lemma_subquery.c.concept_id)))
            elif has_audio == 0:
                return query.where(~Concept.id.in_(select(audio_lemma_subquery.c.concept_id)))

    return query


def build_incomplete_lemma_subquery(visible_language_codes: Optional[List[str]]):
    """Build subquery to find concepts with incomplete lemmas."""
    default_text_subquery = build_default_script_text_subquery()
    base_query = (
        select(Lemma.concept_id)
        .select_from(Lemma)
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .where(
        or_(
            default_text_subquery.c.default_text.is_(None),
            Lemma.ipa.is_(None),
            Lemma.ipa == "",
            Lemma.description.is_(None),
            Lemma.description == ""
        )
    )
    )
    
    if visible_language_codes:
        base_query = base_query.where(Lemma.language_code.in_(visible_language_codes))
    
    return base_query.distinct()


def build_complete_lemma_subquery(visible_language_codes: List[str]):
    """Build subquery to find concepts with complete lemmas for all visible languages."""
    default_text_subquery = build_default_script_text_subquery(visible_language_codes)
    return (
        select(Lemma.concept_id)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .where(
            Lemma.language_code.in_(visible_language_codes),
            Lemma.ipa.isnot(None),
            Lemma.ipa != "",
            Lemma.description.isnot(None),
            Lemma.description != ""
        )
        .group_by(Lemma.concept_id)
        .having(func.count(func.distinct(Lemma.language_code)) == len(visible_language_codes))
        .subquery()
    )


def apply_is_complete_filter(query, is_complete: Optional[int], visible_language_codes: Optional[List[str]]):
    """Apply is_complete filter to concept query."""
    if is_complete is None:
        return query
    
    if visible_language_codes:
        complete_lemma_subquery = build_complete_lemma_subquery(visible_language_codes)
        
        if is_complete == 1:
            # Include only complete concepts (have complete lemmas for all visible languages)
            return query.where(Concept.id.in_(select(complete_lemma_subquery.c.concept_id)))
        elif is_complete == 0:
            # Include only incomplete concepts (do NOT have complete lemmas for all visible languages)
            return query.where(~Concept.id.in_(select(complete_lemma_subquery.c.concept_id)))
    else:
        # If no visible languages specified, check all lemmas for completeness
        incomplete_lemma_subquery = build_incomplete_lemma_subquery(None)
        if is_complete == 1:
            # Include only complete concepts (exclude incomplete)
            return query.where(~Concept.id.in_(incomplete_lemma_subquery))
        elif is_complete == 0:
            # Include only incomplete concepts
            return query.where(Concept.id.in_(incomplete_lemma_subquery))
    
    return query


def build_lemma_search_subquery(search_term: str, visible_language_codes: Optional[List[str]]):
    """Build subquery to find concept_ids that match search in lemmas."""
    default_text_subquery = build_default_script_text_subquery(visible_language_codes)
    query = select(default_text_subquery.c.concept_id).where(
        func.lower(default_text_subquery.c.default_text).like(search_term)
    )
    
    if visible_language_codes:
        query = query.where(default_text_subquery.c.language_code.in_(visible_language_codes))
    
    return query.distinct()


def apply_search_filter(query, search: Optional[str], visible_language_codes: Optional[List[str]]):
    """Apply search filter to concept query."""
    if not search or not search.strip():
        return query
    
    search_term = f"%{search.strip().lower()}%"
    lemma_search_subquery = build_lemma_search_subquery(search_term, visible_language_codes)
    
    # Filter concepts where term matches OR has matching lemmas
    return query.where(
        or_(
            func.lower(Concept.term).like(search_term),
            Concept.id.in_(lemma_search_subquery)
        )
    )


def _new_concepts_subquery(user_id: int, visible_language_codes: Optional[List[str]]):
    """Concepts that have NO user_lemma_script for this user in learning/visible language.
    New cards = concepts that don't have any row in user_lemma_script for the logged-in user
    for lemmas in the visible language.
    Returns a subquery usable in Concept.id.in_(...).
    """
    default_text_subquery = build_default_script_text_subquery(visible_language_codes)

    # Concepts that have at least one lemma in visible language (with valid default script text)
    with_visible_lemma = select(default_text_subquery.c.concept_id).distinct()
    if visible_language_codes:
        with_visible_lemma = with_visible_lemma.where(
            default_text_subquery.c.language_code.in_(visible_language_codes)
        )
    # Concepts that have any user_lemma_script for this user (in visible language)
    has_user_lemma = (
        select(Lemma.concept_id)
        .join(
            UserLemmaScript,
            and_(
                UserLemmaScript.lemma_id == Lemma.id,
                UserLemmaScript.user_id == user_id,
            ),
        )
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .distinct()
    )
    if visible_language_codes:
        has_user_lemma = has_user_lemma.where(Lemma.language_code.in_(visible_language_codes))
    # New = concept has visible lemma AND concept has no user_lemma_script row for this user
    return select(Concept.id).where(
        Concept.id.in_(with_visible_lemma),
        ~Concept.id.in_(has_user_lemma)
    )


def apply_leitner_bins_filter(query, leitner_bin_list: Optional[List[int]], user_id: Optional[int], visible_language_codes: Optional[List[str]]):
    """Apply leitner_bins filter to concept query.

    Optimization: If leitner_bin_list is None or empty, return query unchanged (skip join).
    Otherwise, filters concepts where at least one lemma has a user_lemma_script with the specified bin.

    Bin 0 = "new" = concepts that have NO user_lemma_script for this user in learning/visible language.
    Other bins = concepts that have user_lemma_script rows with that leitner_bin.
    """
    if not leitner_bin_list or len(leitner_bin_list) == 0:
        # All bins selected - skip join
        return query

    if user_id is None:
        # Cannot filter by bins without user_id
        return query

    bins_without_zero = [b for b in leitner_bin_list if b != 0]
    include_new = 0 in leitner_bin_list

    if include_new and not bins_without_zero:
        # Only "new" (bin 0) selected: concepts with no user_lemma_script for user in visible language
        return query.where(Concept.id.in_(_new_concepts_subquery(user_id, visible_language_codes)))
    if include_new and bins_without_zero:
        # New + other bins: new concepts OR concepts with user_lemma_script in those bins
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        user_lemma_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin.in_(bins_without_zero)
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            user_lemma_subquery = user_lemma_subquery.where(Lemma.language_code.in_(visible_language_codes))
        return query.where(
            or_(
                Concept.id.in_(_new_concepts_subquery(user_id, visible_language_codes)),
                Concept.id.in_(user_lemma_subquery)
            )
        )
    # Only explicit bins (no bin 0)
    default_text_subquery = build_default_script_text_subquery(visible_language_codes)
    user_lemma_subquery = (
        select(Lemma.concept_id)
        .join(
            UserLemmaScript,
            and_(
                UserLemmaScript.lemma_id == Lemma.id,
                UserLemmaScript.user_id == user_id,
                UserLemmaScript.leitner_bin.in_(bins_without_zero)
            )
        )
        .join(
            default_text_subquery,
            default_text_subquery.c.lemma_id == Lemma.id,
        )
        .distinct()
    )
    if visible_language_codes:
        user_lemma_subquery = user_lemma_subquery.where(Lemma.language_code.in_(visible_language_codes))
    return query.where(Concept.id.in_(user_lemma_subquery))


def apply_learning_status_filter(query, learning_status_list: Optional[List[str]], user_id: Optional[int], visible_language_codes: Optional[List[str]]):
    """Apply learning_status filter to concept query.

    Optimization: If learning_status_list is None or empty, return query unchanged (skip join).
    Otherwise, filters concepts based on user_lemma_script status:
    - "new": concepts that have NO user_lemma_script for this user in the learning/visible language
    - "due": concepts with lemmas that have user_lemma_script with next_review_at < current_time
    - "practiced": concepts with lemmas that have user_lemma_script with leitner_bin in [1, graduation_bin)
    - "graduated": concepts with lemmas that have user_lemma_script with leitner_bin >= graduation_bin

    Uses OR logic - include concept if any lemma matches any selected status.
    """
    if not learning_status_list or len(learning_status_list) == 0:
        # All statuses selected - skip join
        return query
    
    if user_id is None:
        # Cannot filter by status without user_id
        return query
    
    current_time = datetime.utcnow()
    graduation_bin = get_leitner_graduation_bin()
    
    # Build subqueries for each status and combine with OR
    status_conditions = []
    
    if 'new' in learning_status_list:
        # New = concepts that have NO user_lemma_script for this user in the learning/visible language
        status_conditions.append(Concept.id.in_(_new_concepts_subquery(user_id, visible_language_codes)))
    
    if 'due' in learning_status_list:
        # Concepts with lemmas that have user_lemma_script with next_review_at < current_time
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        due_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.next_review_at.isnot(None),
                    UserLemmaScript.next_review_at <= current_time
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            due_subquery = due_subquery.where(Lemma.language_code.in_(visible_language_codes))
        
        status_conditions.append(Concept.id.in_(due_subquery))
    
    if 'practiced' in learning_status_list:
        # Concepts with lemmas that have user_lemma_script below graduation bin.
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        practiced_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin >= 1,
                    UserLemmaScript.leitner_bin < graduation_bin
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            practiced_subquery = practiced_subquery.where(Lemma.language_code.in_(visible_language_codes))
        
        status_conditions.append(Concept.id.in_(practiced_subquery))
    
    if 'graduated' in learning_status_list:
        # Concepts with lemmas that have user_lemma_script in graduated bins.
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        graduated_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin >= graduation_bin
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            graduated_subquery = graduated_subquery.where(Lemma.language_code.in_(visible_language_codes))
        
        status_conditions.append(Concept.id.in_(graduated_subquery))
    
    if not status_conditions:
        return query
    
    # Combine all conditions with OR
    combined_condition = or_(*status_conditions)
    return query.where(combined_condition)


_WORD_ENTRY_KINDS = ("word", "phrase")


def apply_card_kinds_filter(
    query,
    card_kind_list: Optional[List[str]],
    visible_language_codes: Optional[List[str]] = None,
):
    """Restrict concepts to words or sentences.

    A concept is a word card if any of these hold:

    - any lemma is ``word`` or ``phrase``
    - ``concept.word_type`` is set (POS such as noun/verb)
    - it is linked to a topic with ``word_type = words``

    Otherwise it is a sentence card. Lemma-less Vocab A1/A2/… cards are words
    via topic/concept metadata even before lemmas exist. Classification ignores
    language so a default ``sentence`` lemma on the native side does not pull
    word cards into the sentences filter.
    """
    del visible_language_codes
    if not card_kind_list:
        return query
    want_words = "words" in card_kind_list
    want_sentences = "sentences" in card_kind_list
    if want_words == want_sentences:
        return query
    word_lemma_concepts = (
        select(Lemma.concept_id)
        .where(Lemma.entry_kind.in_(_WORD_ENTRY_KINDS))
        .distinct()
    )
    word_type_concepts = select(Concept.id).where(
        Concept.word_type.isnot(None),
        func.trim(Concept.word_type) != "",
    )
    word_topic_concepts = (
        select(ConceptTopic.concept_id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(Topic.word_type == TopicWordType.WORDS)
        .distinct()
    )
    is_word_card = or_(
        Concept.id.in_(word_lemma_concepts),
        Concept.id.in_(word_type_concepts),
        Concept.id.in_(word_topic_concepts),
    )
    if want_words:
        return query.where(is_word_card)
    return query.where(~is_word_card)


def apply_word_types_filter(query, word_type_list: Optional[List[str]]):
    """Restrict concepts to selected POS values on ``concept.word_type``."""
    if not word_type_list:
        return query
    normalized = [value.strip().lower() for value in word_type_list if value.strip()]
    if not normalized:
        return query
    return query.where(func.lower(func.trim(Concept.word_type)).in_(normalized))


def count_filtered_concepts(session, filter_config: FilterConfig) -> int:
    """Count distinct concepts matching [filter_config]."""
    query = build_filtered_query(filter_config)
    subquery = query.subquery()
    concept_id_col = _concept_id_column_or_none(subquery)
    if concept_id_col is None:
        return 0
    distinct_ids = select(concept_id_col).distinct().subquery()
    return int(session.exec(select(func.count()).select_from(distinct_ids)).one() or 0)


def build_filtered_query(filter_config: FilterConfig):
    """Build base filtered concept query with all filters applied from FilterConfig.
    
    Args:
        filter_config: FilterConfig object with filter parameters
        
    Returns:
        SQLModel query with all filters applied
    """
    parsed = parse_filter_config(filter_config)

    query = select(Concept)
    query = apply_user_id_filter(
        query,
        parsed["user_id"],
        only_own_concepts=bool(parsed.get("only_own_concepts")),
    )
    query = apply_topic_filter(
        query,
        parsed["topic_id_list"],
        parsed["include_without_topic"],
        parsed.get("available_topic_id_list"),
    )
    query = apply_has_images_filter(query, parsed["has_images"])
    query = apply_has_audio_filter(query, parsed["has_audio"], parsed["visible_language_codes"])
    query = apply_is_complete_filter(query, parsed["is_complete"], parsed["visible_language_codes"])
    query = apply_search_filter(query, parsed["search"], parsed["visible_language_codes"])
    query = apply_leitner_bins_filter(query, parsed["leitner_bin_list"], parsed["user_id"], parsed["visible_language_codes"])
    query = apply_learning_status_filter(query, parsed["learning_status_list"], parsed["user_id"], parsed["visible_language_codes"])
    query = apply_card_kinds_filter(query, parsed["card_kind_list"], parsed["visible_language_codes"])
    query = apply_word_types_filter(query, parsed.get("word_type_list"))
    return query


def get_visible_language_codes(filter_config: FilterConfig) -> Optional[List[str]]:
    """Get parsed visible language codes from FilterConfig.
    
    Args:
        filter_config: FilterConfig object with filter parameters
        
    Returns:
        Optional list of visible language codes, or None if not specified
    """
    parsed = parse_filter_config(filter_config)
    return parsed["visible_language_codes"]


def _concept_id_column_or_none(subquery):
    """Best-effort lookup for concept id column on a subquery."""
    for key in ("id", "concept_id"):
        col = subquery.c.get(key)
        if col is not None:
            return col
    return None


def count_concepts_per_topic(
    session,
    *,
    topic_ids: List[int],
    user_id: Optional[int],
    visible_language_codes: List[str],
) -> dict[int, int]:
    """Count visible concepts per topic in one grouped query."""
    counts = {topic_id: 0 for topic_id in topic_ids}
    if not topic_ids:
        return counts
    unique_topic_ids = list(dict.fromkeys(topic_ids))
    filter_config = FilterConfig(
        user_id=user_id,
        visible_languages=",".join(visible_language_codes),
        topic_ids=",".join(str(topic_id) for topic_id in unique_topic_ids),
        include_without_topic=False,
    )
    concept_subquery = build_filtered_query(filter_config).subquery()
    concept_id_col = _concept_id_column_or_none(concept_subquery)
    if concept_id_col is None:
        return counts
    rows = session.exec(
        select(
            ConceptTopic.topic_id,
            func.count(func.distinct(ConceptTopic.concept_id)),
        )
        .where(
            ConceptTopic.topic_id.in_(unique_topic_ids),
            ConceptTopic.concept_id.in_(select(concept_id_col).distinct()),
        )
        .group_by(ConceptTopic.topic_id)
    ).all()
    for topic_id, count in rows:
        counts[int(topic_id)] = int(count or 0)
    return counts


# Backward compatibility: keep the old function name that takes individual parameters
def build_base_filtered_query(
    user_id: Optional[int],
    topic_id_list: Optional[List[int]],
    include_without_topic: bool,
    has_images: Optional[int],
    has_audio: Optional[int],
    is_complete: Optional[int],
    visible_language_codes: Optional[List[str]],
    search: Optional[str],
):
    """Build base filtered concept query with all filters applied.

    This function is kept for backward compatibility. New code should use build_filtered_query() with FilterConfig.
    """
    query = select(Concept)
    query = apply_user_id_filter(query, user_id)
    query = apply_topic_filter(query, topic_id_list, include_without_topic)
    query = apply_has_images_filter(query, has_images)
    query = apply_has_audio_filter(query, has_audio, visible_language_codes)
    query = apply_is_complete_filter(query, is_complete, visible_language_codes)
    query = apply_search_filter(query, search, visible_language_codes)
    return query

