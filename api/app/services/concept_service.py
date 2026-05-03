"""
Concept service for business logic related to concept operations.
"""
import logging
from sqlmodel import Session, select
from typing import Optional, List, Tuple, Any
from datetime import datetime, time, timezone, timedelta
from zoneinfo import ZoneInfo
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError

from app.models.models import (
    Concept,
    ConceptCreationLog,
    FlashcardExportLog,
    GrammarBreakdown,
    GrammarBreakdownUsageLog,
    GrammarCatalogLemma,
    Lemma,
    User,
    UserLemmaScript,
    Exercise,
    Topic,
)
from app.models.user_topic import UserTopic
from app.models.user_notification import UserNotification
from app.models.enums import TopicShareStatus

# Sentinel for "field not provided" in update (allows clearing with None)
NOT_GIVEN: Any = object()
from app.models.concept_topic import ConceptTopic
from app.services.image_service import get_concept_image_path
from app.services.filter_service import apply_user_id_filter, build_filtered_query
from app.services.lemma_script_service import (
    build_default_script_text_subquery,
    get_default_script_texts_for_lemmas,
)
from app.schemas.concept import ConceptResponse
from app.schemas.filter import FilterConfig

logger = logging.getLogger(__name__)


def delete_concept_and_associated_resources(
    session: Session,
    concept_id: int
) -> None:
    """
    Delete a concept and all its associated resources.
    
    This function deletes:
    - All ConceptTopic records for this concept
    - All user progress rows that reference lemmas for this concept
    - All Lemmas for this concept
    - The concept's image file (if it exists)
    - The Concept itself
    
    Args:
        session: Database session
        concept_id: The concept ID to delete
        
    Raises:
        ValueError: If concept not found
    """
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")
    
    # Delete concept's image file if it exists (path is concept_id.jpg)
    image_path = get_concept_image_path(concept_id)
    if image_path.exists():
        try:
            image_path.unlink()
        except OSError:
            pass
    
    # Delete all ConceptTopic records for this concept
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
    ).all()
    for concept_topic in concept_topics:
        session.delete(concept_topic)

    # Delete user_notification rows that reference this concept (card_ready type)
    notifications = session.exec(
        select(UserNotification).where(UserNotification.concept_id == concept_id)
    ).all()
    for n in notifications:
        session.delete(n)

    # Get all lemmas for this concept
    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == concept_id)
    ).all()
    
    # Delete all user progress rows that reference these lemmas
    lemma_ids = [lemma.id for lemma in lemmas]
    if lemma_ids:
        grammar_tags = session.exec(
            select(GrammarCatalogLemma).where(GrammarCatalogLemma.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        for grammar_tag in grammar_tags:
            session.delete(grammar_tag)

        grammar_breakdowns = session.exec(
            select(GrammarBreakdown).where(GrammarBreakdown.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        for grammar_breakdown in grammar_breakdowns:
            session.delete(grammar_breakdown)

        user_lemma_scripts = session.exec(
            select(UserLemmaScript).where(UserLemmaScript.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        user_lemma_script_ids = [row.id for row in user_lemma_scripts if row.id is not None]
        if user_lemma_script_ids:
            exercises = session.exec(
                select(Exercise).where(Exercise.user_lemma_script_id.in_(user_lemma_script_ids))  # type: ignore[arg-type]
            ).all()
            for exercise in exercises:
                exercise.user_lemma_script_id = None
                session.add(exercise)
        for user_lemma_script in user_lemma_scripts:
            session.delete(user_lemma_script)
    
    # Delete all lemmas
    for lemma in lemmas:
        session.delete(lemma)
    
    # Delete the concept
    session.delete(concept)
    
    session.commit()
    logger.info(f"Deleted concept {concept_id} and all associated resources")


def delete_concept_and_associated_resources_no_commit(
    session: Session,
    concept_id: int
) -> None:
    """
    Same as delete_concept_and_associated_resources but does not commit.
    Caller is responsible for committing. Use inside a larger transaction.
    """
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")

    image_path = get_concept_image_path(concept_id)
    if image_path.exists():
        try:
            image_path.unlink()
        except OSError:
            pass

    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
    ).all()
    for concept_topic in concept_topics:
        session.delete(concept_topic)

    notifications = session.exec(
        select(UserNotification).where(UserNotification.concept_id == concept_id)
    ).all()
    for n in notifications:
        session.delete(n)

    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == concept_id)
    ).all()
    lemma_ids = [lemma.id for lemma in lemmas]
    if lemma_ids:
        grammar_tags = session.exec(
            select(GrammarCatalogLemma).where(GrammarCatalogLemma.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        for grammar_tag in grammar_tags:
            session.delete(grammar_tag)

        grammar_breakdowns = session.exec(
            select(GrammarBreakdown).where(GrammarBreakdown.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        for grammar_breakdown in grammar_breakdowns:
            session.delete(grammar_breakdown)

        user_lemma_scripts = session.exec(
            select(UserLemmaScript).where(UserLemmaScript.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        user_lemma_script_ids = [row.id for row in user_lemma_scripts if row.id is not None]
        if user_lemma_script_ids:
            exercises = session.exec(
                select(Exercise).where(Exercise.user_lemma_script_id.in_(user_lemma_script_ids))  # type: ignore[arg-type]
            ).all()
            for exercise in exercises:
                exercise.user_lemma_script_id = None
                session.add(exercise)
        for user_lemma_script in user_lemma_scripts:
            session.delete(user_lemma_script)

    for lemma in lemmas:
        session.delete(lemma)

    session.delete(concept)
    logger.info(f"Deleted concept {concept_id} and all associated resources (no commit)")


def delete_concept_owned_resources_only(session: Session, concept_id: int) -> None:
    """
    Delete a concept and its owned resources (image, ConceptTopic, Lemma, Concept)
    without deleting any user progress rows. Used when deleting a user account:
    only call this for concepts where no other user has user progress for its lemmas.

    Does not commit; caller is responsible for committing.
    """
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")

    image_path = get_concept_image_path(concept_id)
    if image_path.exists():
        try:
            image_path.unlink()
        except OSError:
            pass

    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
    ).all()
    for concept_topic in concept_topics:
        session.delete(concept_topic)

    notifications = session.exec(
        select(UserNotification).where(UserNotification.concept_id == concept_id)
    ).all()
    for n in notifications:
        session.delete(n)

    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == concept_id)
    ).all()
    lemma_ids = [lemma.id for lemma in lemmas]
    if lemma_ids:
        grammar_tags = session.exec(
            select(GrammarCatalogLemma).where(GrammarCatalogLemma.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        for grammar_tag in grammar_tags:
            session.delete(grammar_tag)

        grammar_breakdowns = session.exec(
            select(GrammarBreakdown).where(GrammarBreakdown.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        for grammar_breakdown in grammar_breakdowns:
            session.delete(grammar_breakdown)

    for lemma in lemmas:
        session.delete(lemma)

    session.delete(concept)
    logger.info(f"Deleted concept {concept_id} owned resources only (no user progress deletion)")


from app.core.config import settings


def get_daily_concept_limit(is_subscriber: bool) -> int:
    """Return max concepts a user can create per day."""
    return settings.daily_limit_subscriber if is_subscriber else settings.daily_limit_free


def log_concept_creation_for_quota(session: Session, user_id: int) -> None:
    """Log one card/concept creation for daily quota (concept creation or lemma generation). Caller must commit."""
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    session.add(ConceptCreationLog(user_id=user_id, created_at=now_utc))


def _user_today_utc_range(timezone_str: Optional[str]) -> tuple[datetime, datetime]:
    """
    Return (start_naive, end_naive) in UTC for "today" in the user's timezone.
    Server time is authoritative; we only use timezone to decide which calendar day.
    timezone_str can be:
    - IANA name (e.g. "Europe/Brussels")
    - "offset:MINUTES" (e.g. "offset:60" for UTC+1) from device
    If None or invalid, use UTC.
    """
    now_utc = datetime.now(timezone.utc)
    try:
        if timezone_str and timezone_str.strip():
            s = timezone_str.strip()
            # Device sent UTC offset in minutes (e.g. "offset:60" for UTC+1)
            if s.startswith("offset:"):
                try:
                    offset_minutes = int(s.split(":", 1)[1])
                    offset_minutes = max(-720, min(720, offset_minutes))  # clamp
                    user_now = now_utc + timedelta(minutes=offset_minutes)
                    user_date = user_now.date()
                    # Midnight user's day in UTC: user_date 00:00 - offset
                    start_naive = datetime(
                        user_date.year, user_date.month, user_date.day
                    ) - timedelta(minutes=offset_minutes)
                    end_naive = start_naive + timedelta(days=1)
                    return (start_naive, end_naive)
                except (ValueError, IndexError):
                    pass
            else:
                tz = ZoneInfo(s)
                user_now = now_utc.astimezone(tz)
                user_date = user_now.date()
                start_local = datetime.combine(user_date, time(0, 0, 0), tzinfo=tz)
                end_local = start_local + timedelta(days=1)
                start_utc = start_local.astimezone(timezone.utc)
                end_utc = end_local.astimezone(timezone.utc)
                return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))
    except Exception:
        pass
    # Fallback: UTC today
    start_utc = now_utc.replace(hour=0, minute=0, second=0, microsecond=0)
    end_utc = start_utc + timedelta(days=1)
    return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))


def _user_this_week_utc_range(timezone_str: Optional[str]) -> tuple[datetime, datetime]:
    """
    Return (start_naive, end_naive) in UTC for the current ISO week (Monday 00:00 – next Monday 00:00)
    in the user's timezone. Same timezone_str semantics as _user_today_utc_range.
    """
    now_utc = datetime.now(timezone.utc)
    try:
        if timezone_str and timezone_str.strip():
            s = timezone_str.strip()
            if s.startswith("offset:"):
                try:
                    offset_minutes = int(s.split(":", 1)[1])
                    offset_minutes = max(-720, min(720, offset_minutes))
                    user_now = now_utc + timedelta(minutes=offset_minutes)
                    user_date = user_now.date()
                    # Monday of ISO week: weekday() is 0=Monday in Python
                    days_since_monday = user_date.weekday()
                    monday = user_date - timedelta(days=days_since_monday)
                    start_naive = datetime(
                        monday.year, monday.month, monday.day
                    ) - timedelta(minutes=offset_minutes)
                    end_naive = start_naive + timedelta(days=7)
                    return (start_naive, end_naive)
                except (ValueError, IndexError):
                    pass
            else:
                tz = ZoneInfo(s)
                user_now = now_utc.astimezone(tz)
                user_date = user_now.date()
                days_since_monday = user_date.weekday()
                monday = user_date - timedelta(days=days_since_monday)
                start_local = datetime.combine(monday, time(0, 0, 0), tzinfo=tz)
                end_local = start_local + timedelta(days=7)
                start_utc = start_local.astimezone(timezone.utc)
                end_utc = end_local.astimezone(timezone.utc)
                return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))
    except Exception:
        pass
    # Fallback: UTC week (Monday 00:00)
    start_utc = now_utc.replace(hour=0, minute=0, second=0, microsecond=0)
    days_since_monday = start_utc.date().weekday()
    start_utc = start_utc - timedelta(days=days_since_monday)
    end_utc = start_utc + timedelta(days=7)
    return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))


def get_weekly_export_count(
    session: Session,
    user_id: int,
    timezone_str: Optional[str] = None,
) -> int:
    """
    Count flashcard exports by user this week (ISO week in user's timezone).
    """
    start_naive, end_naive = _user_this_week_utc_range(timezone_str)
    count = session.exec(
        select(func.count(FlashcardExportLog.id)).where(
            FlashcardExportLog.user_id == user_id,
            FlashcardExportLog.created_at >= start_naive,
            FlashcardExportLog.created_at < end_naive,
        )
    ).one()
    return count or 0


def get_weekly_export_limit(is_subscriber: bool) -> Optional[int]:
    """Return max exports per week for the user. None means unlimited (subscribers)."""
    if is_subscriber:
        return None
    return settings.weekly_export_limit_free


def log_flashcard_export(session: Session, user_id: int) -> None:
    """Log one flashcard export for weekly quota. Caller must commit."""
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    session.add(FlashcardExportLog(user_id=user_id, created_at=now_utc))


def get_daily_concept_creation_count(
    session: Session,
    user_id: int,
    timezone_str: Optional[str] = None,
) -> int:
    """
    Count concept creations by user today in the user's timezone.
    Uses concept_creation_log so deletions do not reduce the count (quota is "created today").
    Server time is used; timezone only defines which calendar day "today" is.
    """
    start_naive, end_naive = _user_today_utc_range(timezone_str)
    count = session.exec(
        select(func.count(ConceptCreationLog.id)).where(
            ConceptCreationLog.user_id == user_id,
            ConceptCreationLog.created_at >= start_naive,
            ConceptCreationLog.created_at < end_naive,
        )
    ).one()
    return count or 0


def get_daily_grammar_breakdown_limit(is_subscriber: bool) -> int:
    """Return max grammar breakdowns a user can request per day."""
    return (
        settings.grammar_breakdown_limit_subscriber
        if is_subscriber
        else settings.grammar_breakdown_limit_free
    )


def get_daily_grammar_breakdown_count(
    session: Session,
    user_id: int,
    timezone_str: Optional[str] = None,
) -> int:
    """
    Count grammar breakdown requests by user today in the user's timezone.
    """
    start_naive, end_naive = _user_today_utc_range(timezone_str)
    count = session.exec(
        select(func.count(GrammarBreakdownUsageLog.id)).where(
            GrammarBreakdownUsageLog.user_id == user_id,
            GrammarBreakdownUsageLog.created_at >= start_naive,
            GrammarBreakdownUsageLog.created_at < end_naive,
        )
    ).one()
    return count or 0


def log_grammar_breakdown_for_quota(session: Session, user_id: int) -> None:
    """Log one grammar breakdown request for daily quota. Caller must commit."""
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    session.add(GrammarBreakdownUsageLog(user_id=user_id, created_at=now_utc))


def user_can_edit_topic(session: Session, topic_id: int, user_id: int) -> bool:
    """True if user has UserTopic.owner for the topic (can edit / assign concepts)."""
    return session.exec(
        select(1).where(
            UserTopic.topic_id == topic_id,
            UserTopic.user_id == user_id,
            UserTopic.owner == True,  # noqa: E712
            (
                (UserTopic.share_requested_by_user_id.is_(None)) |
                (UserTopic.share_status == TopicShareStatus.ACCEPTED.value)
            ),
        )
    ).first() is not None


def user_can_edit_concept(session: Session, concept_id: int, user_id: int) -> bool:
    """True if user owns the concept or can edit at least one topic the concept belongs to."""
    concept = session.get(Concept, concept_id)
    if not concept:
        return False
    user = session.get(User, user_id)
    if user is not None and getattr(user, "is_admin", False):
        return True
    if concept.user_id == user_id:
        return True
    topic_ids = [
        ct.topic_id
        for ct in session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
    ]
    return any(user_can_edit_topic(session, tid, user_id) for tid in topic_ids)


def validate_user_can_assign_to_topics(session: Session, topic_ids: List[int], user_id: int) -> None:
    """
    Validate that the user can assign concepts to all provided topics (owner or shared).

    Raises:
        ValueError: If any topic is not found or user cannot edit it
    """
    for topic_id in topic_ids:
        topic = session.get(Topic, topic_id)
        if not topic:
            raise ValueError(f"Topic with ID {topic_id} not found")
        if not user_can_edit_topic(session, topic_id, user_id):
            raise ValueError(
                f"Cannot assign concept to topic {topic_id} - you do not have edit access to this topic"
            )


def validate_user_owns_topics(session: Session, topic_ids: List[int], user_id: int) -> None:
    """
    Validate that a user owns all provided topics.
    
    Args:
        session: Database session
        topic_ids: List of topic IDs to validate
        user_id: User ID to check ownership against
        
    Raises:
        ValueError: If any topic is not found or user doesn't own it
    """
    for topic_id in topic_ids:
        topic = session.get(Topic, topic_id)
        if not topic:
            raise ValueError(f"Topic with ID {topic_id} not found")
        # User must be an owner of the topic (UserTopic.owner=True)
        owner_row = session.exec(
            select(1).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == user_id,
                UserTopic.owner == True,  # noqa: E712
            )
        ).first()
        if not owner_row:
            raise ValueError(f"Cannot assign concept to topic {topic_id} - you are not an owner of this topic")


def create_concept_with_topics(
    session: Session,
    term: str,
    user_id: int,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    topic_ids: Optional[List[int]] = None,
    photo_created_at: Optional[datetime] = None,
) -> Concept:
    """
    Create a concept and associate it with topics.

    Args:
        session: Database session
        term: Concept term
        user_id: User ID creating the concept
        description: Optional concept description
        attribution: Optional attribution (e.g. photo credit)
        topic_ids: Optional list of topic IDs to associate
        photo_created_at: Optional photo timestamp (e.g. from EXIF)

    Returns:
        The created Concept

    Raises:
        ValueError: If validation fails
        IntegrityError: If database constraint violation occurs
    """
    # Validate term is not empty
    term_stripped = term.strip()
    if not term_stripped:
        raise ValueError("Term cannot be empty")

    # Validate that user can assign to all provided topics (owner or shared)
    if topic_ids:
        validate_user_can_assign_to_topics(session, topic_ids, user_id)

    # Create concept (naive UTC so daily count uses same timebase; prevents device time cheating)
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    concept = Concept(
        term=term_stripped,
        description=description.strip() if description else None,
        attribution=attribution.strip() if attribution else None,
        user_id=user_id,
        photo_created_at=photo_created_at,
        created_at=now_utc,
    )
    
    session.add(concept)
    session.commit()
    session.refresh(concept)
    
    # Create ConceptTopic entries if topic_ids provided
    if topic_ids:
        for topic_id in topic_ids:
            concept_topic = ConceptTopic(concept_id=concept.id, topic_id=topic_id)
            session.add(concept_topic)
        session.commit()
    
    logger.info(f"Created concept {concept.id} with {len(topic_ids) if topic_ids else 0} topics")
    return concept


def update_concept_logic(
    session: Session,
    concept_id: int,
    user_id: int,
    term: Optional[str] = None,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    topic_ids: Optional[List[int]] = None,
    photo_created_at: Any = NOT_GIVEN,
) -> Concept:
    """
    Update a concept with validation and topic management.

    Args:
        session: Database session
        concept_id: The concept ID to update
        user_id: User ID of the user making the update (must own the concept)
        term: Optional new term (cannot be empty if provided)
        description: Optional new description
        attribution: Optional new attribution
        topic_ids: Optional list of topic IDs to associate (replaces existing)
        photo_created_at: Optional photo timestamp

    Returns:
        The updated Concept

    Raises:
        ValueError: If validation fails (concept not found, user doesn't own it, etc.)
        IntegrityError: If database constraint violation occurs
    """
    # Get the concept
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")
    
    # Verify user can edit the concept (owner or has edit access via shared topic)
    if not user_can_edit_concept(session, concept_id, user_id):
        raise ValueError("Cannot update another user's concept")
    
    # Track if any updates were made
    updated = False
    
    # Update fields if provided
    if term is not None:
        term_stripped = term.strip()
        if not term_stripped:
            raise ValueError("Term cannot be empty")
        concept.term = term_stripped
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True
    
    if description is not None:
        concept.description = description.strip() if description else None
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    if attribution is not None:
        concept.attribution = attribution.strip() if attribution else None
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    if photo_created_at is not NOT_GIVEN:
        concept.photo_created_at = photo_created_at if photo_created_at is not None else None
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    # Handle topic_ids update
    if topic_ids is not None:
        # Validate that user can assign to all provided topics (owner or shared)
        if topic_ids:
            validate_user_can_assign_to_topics(session, topic_ids, user_id)
        
        # Delete existing ConceptTopic entries for this concept
        existing_concept_topics = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
        for ct in existing_concept_topics:
            session.delete(ct)
        
        # Create new ConceptTopic entries
        if topic_ids:
            for topic_id in topic_ids:
                concept_topic = ConceptTopic(concept_id=concept.id, topic_id=topic_id)
                session.add(concept_topic)
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True
    
    # Only commit if there were actual updates
    if updated:
        try:
            session.add(concept)
            session.commit()
            session.refresh(concept)
            logger.info(f"Updated concept {concept_id}")
        except IntegrityError as e:
            session.rollback()
            raise IntegrityError(
                statement=e.statement,
                params=e.params,
                orig=e.orig
            ) from e
    
    return concept


def get_concepts_paginated(
    session: Session,
    skip: int = 0,
    limit: int = 100
) -> List[Concept]:
    """
    Get all concepts with pagination.
    
    Args:
        session: Database session
        skip: Number of concepts to skip
        limit: Maximum number of concepts to return
    
    Returns:
        List of concepts ordered by created_at descending
    """
    return session.exec(
        select(Concept).offset(skip).limit(limit).order_by(Concept.created_at.desc())  # type: ignore[attr-defined]
    ).all()


def get_concept_by_id(
    session: Session,
    concept_id: int
) -> Optional[Concept]:
    """
    Get a concept by ID.
    
    Args:
        session: Database session
        concept_id: The concept ID
    
    Returns:
        The concept if found, None otherwise
    """
    return session.get(Concept, concept_id)


def get_concepts_by_term(
    session: Session,
    term: str
) -> List[Concept]:
    """
    Get all concepts that match the given term (case-insensitive partial matching).
    
    Args:
        session: Database session
        term: The term to search for
    
    Returns:
        List of concepts matching the term, ordered by created_at descending
    """
    search_term = term.strip()
    return session.exec(
        select(Concept).where(
            Concept.term.isnot(None),  # type: ignore[attr-defined]
            Concept.term.ilike(f"%{search_term}%")  # type: ignore[attr-defined]
        ).order_by(Concept.created_at.desc())  # type: ignore[attr-defined]
    ).all()


def get_total_concept_count(
    session: Session,
    user_id: Optional[int] = None
) -> int:
    """
    Get the total count of concepts the user has access to (same as dictionary).
    - If user_id is provided: concepts where user is owner (Concept.user_id == user_id),
      or concepts from public topics where user has subscribed, or from private topics
      where user has shared (via UserTopic).
    - If user_id is None (logged out): 0 (no concepts visible).
    """
    from sqlalchemy import func

    base_query = select(Concept)
    filtered_query = apply_user_id_filter(base_query, user_id)
    count_query = select(func.count()).select_from(filtered_query.subquery())
    return session.exec(count_query).one()


def get_concept_count_with_lemmas_for_languages(
    session: Session,
    language_codes: List[str]
) -> int:
    """
    Get the count of concepts that have lemmas with terms for all of the given languages.
    
    Args:
        session: Database session
        language_codes: List of language codes (e.g., ["en", "fr", "es"])
    
    Returns:
        Count of concepts that have lemmas with terms for all specified languages
    """
    # Get all lemmas with default script text, filtered by the specified languages.
    default_text_subquery = build_default_script_text_subquery(language_codes)
    all_lemmas = session.exec(
        select(Lemma)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .where(
            Lemma.language_code.in_(language_codes),
        )
    ).all()
    
    # Group lemmas by concept_id and language_code
    concept_lemmas_map = {}
    for lemma in all_lemmas:
        if lemma.concept_id not in concept_lemmas_map:
            concept_lemmas_map[lemma.concept_id] = {}
        concept_lemmas_map[lemma.concept_id][lemma.language_code] = lemma
    
    # Count concepts that have lemmas for all specified languages
    count = 0
    for concept_id, lang_lemmas in concept_lemmas_map.items():
        # Check if this concept has lemmas for all specified languages
        has_all_lemmas = True
        for lang_code in language_codes:
            if lang_code not in lang_lemmas:
                has_all_lemmas = False
                break
        if has_all_lemmas:
            count += 1
    
    return count


def get_concepts_with_missing_languages_data(
    session: Session,
    concept_query,
    language_codes: List[str]
) -> Tuple[List[Concept], dict]:
    """
    Get concepts and their lemmas for missing languages analysis.
    
    Args:
        session: Database session
        concept_query: Pre-built query for concepts (with filters applied)
        language_codes: List of language codes to check
    
    Returns:
        Tuple of (list of concepts, dict mapping concept_id to dict of language_code to lemma)
    """
    from sqlalchemy import func
    
    # Get all concepts with filters applied (no pagination)
    all_concepts = session.exec(
        concept_query.order_by(func.lower(Concept.term).asc())
    ).all()
    
    # Get all lemmas for the specified languages
    lemmas = session.exec(
        select(Lemma).where(Lemma.language_code.in_(language_codes))
    ).all()
    
    # Group lemmas by concept_id and language_code, storing the full lemma object
    concept_lemmas_map = {}
    for lemma in lemmas:
        if lemma.concept_id not in concept_lemmas_map:
            concept_lemmas_map[lemma.concept_id] = {}
        concept_lemmas_map[lemma.concept_id][lemma.language_code.lower()] = lemma
    
    return all_concepts, concept_lemmas_map


def _is_lemma_incomplete(default_text: Optional[str], ipa: Optional[str], description: Optional[str]) -> bool:
    """True if lemma is considered incomplete (missing default script text, ipa, or description)."""
    def empty(s: Optional[str]) -> bool:
        return s is None or (isinstance(s, str) and not s.strip())
    return empty(default_text) or empty(ipa) or empty(description)


def get_generate_preview_counts(
    session: Session,
    filter_config: FilterConfig,
    visible_language_codes: List[str],
) -> Tuple[int, List[Tuple[str, int]]]:
    """
    Get counts of affected cards and lemmas per language for the generate-preview endpoint.
    Uses the same filters as the dictionary. Two queries: distinct concept IDs, then lemmas.

    Returns:
        (total_affected_cards, [(language_code, count), ...])
    """
    if not visible_language_codes:
        return 0, []

    concept_query = build_filtered_query(filter_config)
    concept_ids_subquery = concept_query.subquery()
    distinct_ids_query = select(concept_ids_subquery.c.id).distinct()
    concept_ids = list(session.exec(distinct_ids_query).all())

    if not concept_ids:
        return 0, [(lang, 0) for lang in visible_language_codes]

    lang_lower = [c.lower() for c in visible_language_codes]
    lemmas = session.exec(
        select(Lemma).where(
            Lemma.concept_id.in_(concept_ids),
            Lemma.language_code.in_(lang_lower),
        )
    ).all()
    default_text_by_lemma_id = get_default_script_texts_for_lemmas(
        session,
        [lemma.id for lemma in lemmas if lemma.id is not None],
    )

    # (concept_id, language_code) -> lemma (for completeness check)
    lemma_map: dict[Tuple[int, str], Lemma] = {}
    for lem in lemmas:
        key = (lem.concept_id, lem.language_code.lower())
        lemma_map[key] = lem

    # For each (concept_id, lang): missing if no lemma or incomplete
    missing_per_lang: dict[str, set[int]] = {lang: set() for lang in lang_lower}
    affected_concept_ids = set()

    for cid in concept_ids:
        for lang in lang_lower:
            lem = lemma_map.get((cid, lang))
            if lem is None:
                missing_per_lang[lang].add(cid)
                affected_concept_ids.add(cid)
            elif _is_lemma_incomplete(
                default_text_by_lemma_id.get(lem.id, "") if lem.id is not None else "",
                lem.ipa,
                lem.description,
            ):
                missing_per_lang[lang].add(cid)
                affected_concept_ids.add(cid)

    total_affected = len(affected_concept_ids)
    lemmas_per_language = [(lang, len(missing_per_lang[lang])) for lang in lang_lower]
    return total_affected, lemmas_per_language


def populate_concept_topic_ids(concept: Concept, session: Session) -> List[int]:
    """Helper function to get topic_ids for a concept from ConceptTopic table.
    
    Args:
        concept: The concept object
        session: Database session
        
    Returns:
        List of topic IDs associated with the concept
    """
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
    ).all()
    return [ct.topic_id for ct in concept_topics]


def create_concept_response(concept: Concept, session: Session, topic_ids: Optional[List[int]] = None) -> ConceptResponse:
    """Create ConceptResponse with populated topic_ids.
    
    Args:
        concept: The concept object
        session: Database session (only used if topic_ids not provided)
        topic_ids: Optional list of topic IDs to use directly (avoids database query)
        
    Returns:
        ConceptResponse with topic_ids populated
    """
    # Use provided topic_ids if available, otherwise query from database
    if topic_ids is None:
        topic_ids = populate_concept_topic_ids(concept, session)
    concept_dict = ConceptResponse.model_validate(concept).model_dump()
    concept_dict['topic_ids'] = topic_ids
    # Note: topics list is not included in ConceptResponse, only topic_ids
    # The frontend will need to fetch topic details separately if needed
    return ConceptResponse(**concept_dict)

