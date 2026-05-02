"""
Filter service for parsing and applying concept filters.
"""
from fastapi import HTTPException, status
from sqlmodel import select, func, or_
from sqlalchemy import and_
from typing import Optional, List
from datetime import datetime
from app.models.models import Concept, Lemma, ConceptTopic, Topic, UserTopic
from app.models.user_lemma_script import UserLemmaScript
from app.models.enums import TopicVisibility
from app.models.enums import TopicShareStatus
from app.schemas.filter import FilterConfig
from app.services.image_service import get_concept_ids_with_images
from app.services.audio_service import get_lemma_ids_with_audio
from app.services.lemma_script_service import build_default_script_text_subquery


# ============================================================================
# Parameter Parsing Helpers
# ============================================================================

def parse_visible_languages(visible_languages: Optional[str]) -> Optional[List[str]]:
    """Parse visible_languages parameter into a list of language codes."""
    if not visible_languages:
        return None
    return [lang.strip().lower() for lang in visible_languages.split(',') if lang.strip()]


def parse_topic_ids(topic_ids: Optional[str]) -> Optional[List[int]]:
    """Parse topic_ids parameter into a list of topic IDs.
    None = not sent (no topic filter). [] = explicit empty (no topics selected).
    """
    if topic_ids is None:
        return None
    if not topic_ids.strip():
        return []
    try:
        return [int(tid.strip()) for tid in topic_ids.split(',') if tid.strip()]
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="topic_ids must be comma-separated integers"
        ) from exc


def parse_leitner_bins(leitner_bins: Optional[str]) -> Optional[List[int]]:
    """Parse leitner_bins parameter into a list of bin numbers."""
    if not leitner_bins:
        return None
    try:
        return [int(bin_str.strip()) for bin_str in leitner_bins.split(',') if bin_str.strip()]
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="leitner_bins must be comma-separated integers"
        ) from exc


def parse_learning_status(learning_status: Optional[str]) -> Optional[List[str]]:
    """Parse learning_status parameter into a list of status values."""
    if not learning_status:
        return None
    status_list = [s.strip().lower() for s in learning_status.split(',') if s.strip()]
    valid_statuses = {'new', 'due', 'practiced', 'graduated'}
    # Backward compatibility: treat 'learned' as 'practiced'
    normalized = ['practiced' if s == 'learned' else s for s in status_list]
    for s in normalized:
        if s not in valid_statuses:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid learning_status: {s}. Must be one of: new, due, practiced, graduated"
            )
    return normalized


def parse_filter_config(filter_config: FilterConfig) -> dict:
    """Parse FilterConfig into internal representation with parsed values.

    Returns a dictionary with parsed filter values.
    """
    return {
        "user_id": filter_config.user_id,
        "visible_language_codes": parse_visible_languages(filter_config.visible_languages),
        "topic_id_list": parse_topic_ids(filter_config.topic_ids),
        "include_without_topic": filter_config.include_without_topic,
        "has_images": filter_config.has_images,
        "has_audio": filter_config.has_audio,
        "is_complete": filter_config.is_complete,
        "search": filter_config.search,
        "leitner_bin_list": parse_leitner_bins(filter_config.leitner_bins),
        "learning_status_list": parse_learning_status(filter_config.learning_status),
        "only_own_concepts": getattr(filter_config, "only_own_concepts", None),
    }


# ============================================================================
# Query Filter Building Helpers
# ============================================================================

def apply_user_id_filter(query, user_id: Optional[int], only_own_concepts: bool = False):
    """Apply user_id filter to concept query.

    All concepts have a required user_id. When user_id is set:
    - If only_own_concepts is True: only concepts belonging to this user (Concept.user_id == user_id).
    - Otherwise show:
      1. Concepts belonging to this user (Concept.user_id == user_id)
      2. Concepts from public topics where user has subscribed=True (concept belongs to topic owner)
      3. Concepts from topics the user can edit (owner or shared=True), regardless of who created the concept
    When user_id is None (logged out), show no concepts.
    """
    if user_id is None:
        return query.where(False)  # Logged out: no concepts

    if only_own_concepts:
        return query.where(Concept.user_id == user_id)

    # Concepts in subscribed (public) topics: concept's user must be one of the topic's owners
    # correlate(Topic) so Topic.id is taken from the outer query and the subquery keeps a FROM clause
    topic_owners = (
        select(UserTopic.user_id)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.owner == True,  # noqa: E712
        )
        .correlate(Topic)
    )
    subscribed_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(UserTopic, and_(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id == user_id,
            UserTopic.subscribed == True  # type: ignore
        ))
        .join(Concept, Concept.id == ConceptTopic.concept_id)
        .where(
            and_(
                Topic.visibility == TopicVisibility.PUBLIC,
                Concept.user_id.in_(topic_owners)
            )
        )
        .distinct()
        .subquery()
    )

    # Concepts in topics the user can edit (owner or shared=True), regardless of creator.
    # This covers:
    # - Own topics (UserTopic.owner=True)
    # - Private topics shared with the user (UserTopic.shared=True)
    editable_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(UserTopic, and_(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id == user_id,
            or_(
                and_(
                    UserTopic.owner == True,  # noqa: E712
                    or_(
                        UserTopic.share_requested_by_user_id.is_(None),
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                ),
                and_(
                    UserTopic.shared == True,  # type: ignore
                    UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                ),
            ),
        ))
        .distinct()
        .subquery()
    )

    return query.where(
        or_(
            Concept.user_id == user_id,
            Concept.id.in_(select(subscribed_topics_subquery.c.concept_id)),
            Concept.id.in_(select(editable_topics_subquery.c.concept_id)),
        )
    )


def concept_dictionary_visible_for_user(user_id_column):
    """
    SQL boolean expression: the outer `Concept` row is visible to the user identified by
    `user_id_column` (e.g. ``User.id`` in a join). Same rules as
    ``apply_user_id_filter(..., only_own_concepts=False)``: own concepts, subscribed public topics,
    and editable/shared topics.

    Use after joining ``Lemma`` to ``Concept`` and the viewer ``User`` (``Lemma.concept_id == Concept.id``).
    """
    topic_owners = (
        select(UserTopic.user_id)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.owner == True,  # noqa: E712
        )
        .correlate(Topic)
    )
    subscribed_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(
            UserTopic,
            and_(
                UserTopic.topic_id == Topic.id,
                UserTopic.user_id == user_id_column,
                UserTopic.subscribed == True,  # type: ignore
            ),
        )
        .join(Concept, Concept.id == ConceptTopic.concept_id)
        .where(
            and_(
                Topic.visibility == TopicVisibility.PUBLIC,
                Concept.user_id.in_(topic_owners),
            )
        )
        .distinct()
        .subquery()
    )
    editable_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(
            UserTopic,
            and_(
                UserTopic.topic_id == Topic.id,
                UserTopic.user_id == user_id_column,
                or_(
                    and_(
                        UserTopic.owner == True,  # noqa: E712
                        or_(
                            UserTopic.share_requested_by_user_id.is_(None),
                            UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                        ),
                    ),
                    and_(
                        UserTopic.shared == True,  # type: ignore
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                ),
            ),
        )
        .distinct()
        .subquery()
    )
    return or_(
        Concept.user_id == user_id_column,
        Concept.id.in_(select(subscribed_topics_subquery.c.concept_id)),
        Concept.id.in_(select(editable_topics_subquery.c.concept_id)),
    )


def apply_topic_filter(
    query,
    topic_id_list: Optional[List[int]],
    include_without_topic: bool,
):
    """Apply topic filter to concept query.

    - topic_id_list None: no topic filter (show all).
    - topic_id_list []: no topics selected; if include_without_topic → only concepts
      without topic, else → only concepts with at least one topic.
    - topic_id_list [1,2,3]: concepts in those topics; if include_without_topic also
      include concepts without topic.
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
        if include_without_topic:
            # Those topics OR no topic
            return query.where(
                or_(
                    Concept.id.in_(topic_subquery),
                    Concept.id.not_in(concepts_with_any_topic),
                )
            )
        return query.where(Concept.id.in_(topic_subquery))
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
    """Apply has_images filter to concept query (based on image file existence on disk)."""
    if has_images is None:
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
    """Apply has_audio filter to concept query.
    
    Audio is determined by lemma audio file existence on disk. If visible_language_codes
    is provided, checks that ALL visible languages have audio. Otherwise checks if any lemma has audio.
    """
    if has_audio is None:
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
    - "practiced": concepts with lemmas that have user_lemma_script with leitner_bin 1-9
    - "graduated": concepts with lemmas that have user_lemma_script with leitner_bin >= 10

    Uses OR logic - include concept if any lemma matches any selected status.
    """
    if not learning_status_list or len(learning_status_list) == 0:
        # All statuses selected - skip join
        return query
    
    if user_id is None:
        # Cannot filter by status without user_id
        return query
    
    current_time = datetime.utcnow()
    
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
        # Concepts with lemmas that have user_lemma_script with leitner_bin 1-9
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        practiced_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin >= 1,
                    UserLemmaScript.leitner_bin < 10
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
        # Concepts with lemmas that have user_lemma_script with leitner_bin >= 10
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        graduated_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin >= 10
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
    )
    query = apply_has_images_filter(query, parsed["has_images"])
    query = apply_has_audio_filter(query, parsed["has_audio"], parsed["visible_language_codes"])
    query = apply_is_complete_filter(query, parsed["is_complete"], parsed["visible_language_codes"])
    query = apply_search_filter(query, parsed["search"], parsed["visible_language_codes"])
    query = apply_leitner_bins_filter(query, parsed["leitner_bin_list"], parsed["user_id"], parsed["visible_language_codes"])
    query = apply_learning_status_filter(query, parsed["learning_status_list"], parsed["user_id"], parsed["visible_language_codes"])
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

