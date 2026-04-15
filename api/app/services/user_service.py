"""
User service for business logic related to user operations.
"""
import logging
import re
from sqlmodel import Session, select, func, delete
from typing import Dict, Any, List, Optional, Tuple
from sqlalchemy import and_, or_, update
from sqlalchemy.orm import aliased
from collections import defaultdict
from datetime import datetime, timezone, timedelta

from app.models.models import (
    User,
    Exercise,
    Lesson,
    Lemma,
    Concept,
    UserTopic,
    Topic,
    ConceptTopic,
    UserNotification,
    ConceptCreationLog,
    FlashcardExportLog,
    GrammarBreakdownUsageLog,
    UserAuthIdentity,
    UserDeviceToken,
    Subscription,
    Trophy,
)
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_notification import UserNotificationType
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.push_service import send_trophy_awarded_push
from app.schemas.leaderboard import (
    UserLanguageStat,
    UserWithStatsResponse,
    TimeFrame,
)
from app.services.subscription_service import get_subscriber_user_ids

logger = logging.getLogger(__name__)


def get_time_frame_start(time_frame: TimeFrame) -> Optional[datetime]:
    """Get the start datetime for a given time frame.
    
    Args:
        time_frame: TimeFrame enum value
        
    Returns:
        Start datetime for the time frame (week, month, or year).
    """
    now = datetime.now(timezone.utc)
    
    if time_frame == TimeFrame.WEEK:
        # Get Monday 00:00:00 of current week
        days_since_monday = now.weekday()  # Monday is 0
        monday = now.replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=days_since_monday)
        return monday
    elif time_frame == TimeFrame.MONTH:
        # Get 1st day of current month 00:00:00
        first_day = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
        return first_day
    elif time_frame == TimeFrame.YEAR:
        # Get 1st day of current year 00:00:00
        first_day = now.replace(month=1, day=1, hour=0, minute=0, second=0, microsecond=0)
        return first_day
    else:
        return None


def get_time_frame_range(
    time_frame: TimeFrame, period_offset: int
) -> Tuple[Optional[datetime], Optional[datetime]]:
    """Get (start, end) datetime range for a time frame and period offset.
    
    Args:
        time_frame: TimeFrame enum value (week, month, year).
        period_offset: 0 = current period (end=now), -1 = previous, -2 = two ago, etc.
        
    Returns:
        (start, end) in UTC. end is exclusive. For offset 0, end is now (open period).
        (None, None) for invalid offset (e.g. positive).
    """
    if period_offset > 0:
        return (None, None)
    now = datetime.now(timezone.utc)
    if time_frame == TimeFrame.WEEK:
        days_since_monday = now.weekday()
        this_monday = now.replace(
            hour=0, minute=0, second=0, microsecond=0
        ) - timedelta(days=days_since_monday)
        if period_offset == 0:
            return (this_monday, now)
        start = this_monday + timedelta(days=period_offset * 7)
        end = this_monday + timedelta(days=(period_offset + 1) * 7)
        return (start, end)
    if time_frame == TimeFrame.MONTH:
        first_this_month = now.replace(
            day=1, hour=0, minute=0, second=0, microsecond=0
        )
        if period_offset == 0:
            return (first_this_month, now)
        year, month = now.year, now.month
        for _ in range(abs(period_offset)):
            month -= 1
            if month < 1:
                month += 12
                year -= 1
        start = datetime(year, month, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        end_month = month + 1
        end_year = year
        if end_month > 12:
            end_month = 1
            end_year += 1
        end = datetime(end_year, end_month, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        return (start, end)
    if time_frame == TimeFrame.YEAR:
        first_this_year = now.replace(
            month=1, day=1, hour=0, minute=0, second=0, microsecond=0
        )
        if period_offset == 0:
            return (first_this_year, now)
        year = now.year + period_offset
        start = datetime(year, 1, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        end = datetime(year + 1, 1, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        return (start, end)
    return (None, None)


def delete_user_data(
    session: Session,
    user_id: int
) -> Dict[str, Any]:
    """
    Delete all exercises, user_lemma_script rows, and lessons for a user.
    
    This function deletes in the correct order to respect foreign key constraints:
    1. All Exercises (they reference user_lemma_script via foreign key)
    2. All UserLemmaScript rows (they reference lemmas, scripts, and users)
    3. All Lessons (they reference users)
    
    Args:
        session: Database session
        user_id: The user ID whose data should be deleted
        
    Returns:
        Dict with counts of deleted items:
        {
            'exercises_deleted': int,
            'user_lemma_scripts_deleted': int,
            'lessons_deleted': int
        }
        
    Raises:
        ValueError: If user not found
    """
    # Verify user exists
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")
    
    # Get all user_lemma_script rows for this user
    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    
    user_lemma_script_ids = [ul.id for ul in user_lemma_scripts]
    
    # 1. Delete all Exercises that reference these user_lemma_script rows
    exercises_deleted = 0
    if user_lemma_script_ids:
        exercises = session.exec(
            select(Exercise).where(Exercise.user_lemma_script_id.in_(user_lemma_script_ids))  # type: ignore
        ).all()
        exercises_deleted = len(exercises)
        for exercise in exercises:
            session.delete(exercise)
    
    # 2. Delete all UserLemmaScript rows for this user
    user_lemma_scripts_deleted = len(user_lemma_scripts)
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)
    
    # 3. Delete all Lessons for this user
    lessons = session.exec(
        select(Lesson).where(Lesson.user_id == user_id)
    ).all()
    lessons_deleted = len(lessons)
    for lesson in lessons:
        session.delete(lesson)
    
    # Commit all deletions
    session.commit()
    
    logger.info(
        f"Deleted user data for user {user_id}: "
        f"{exercises_deleted} exercises, "
            f"{user_lemma_scripts_deleted} user_lemma_script rows, "
        f"{lessons_deleted} lessons"
    )
    
    return {
        'exercises_deleted': exercises_deleted,
        'user_lemma_scripts_deleted': user_lemma_scripts_deleted,
        'lessons_deleted': lessons_deleted
    }


def delete_user_account(session: Session, user_id: int) -> None:
    """
    Permanently delete a user and all data owned by or tied to that user only.
    Does not delete shared resources (e.g. Topic rows, other users' UserLemmaScript rows).
    Deletion order respects foreign key constraints. Single transaction (one commit at end).
    """
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    firebase_uid = (user.firebase_uid or "").strip() or None

    # 1. Exercises (via user's user_lemma_script rows)
    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    user_lemma_script_ids = [ul.id for ul in user_lemma_scripts]
    if user_lemma_script_ids:
        exercises = session.exec(
            select(Exercise).where(Exercise.user_lemma_script_id.in_(user_lemma_script_ids))  # type: ignore
        ).all()
        for exercise in exercises:
            session.delete(exercise)

    # 2. UserLemmaScript rows (cards)
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    # 3. Lessons
    lessons = session.exec(select(Lesson).where(Lesson.user_id == user_id)).all()
    for lesson in lessons:
        session.delete(lesson)

    # 4. UserTopics (subscriptions/ownership links; do not delete Topic rows)
    user_topics = session.exec(select(UserTopic).where(UserTopic.user_id == user_id)).all()
    for ut in user_topics:
        session.delete(ut)

    # 5. UserNotifications (recipient or actor)
    notifications = session.exec(
        select(UserNotification).where(
            (UserNotification.user_id == user_id) | (UserNotification.actor_user_id == user_id)
        )
    ).all()
    for notif in notifications:
        session.delete(notif)

    # 6. ConceptCreationLog
    logs = session.exec(select(ConceptCreationLog).where(ConceptCreationLog.user_id == user_id)).all()
    for log in logs:
        session.delete(log)

    # 6b. FlashcardExportLog
    export_logs = session.exec(select(FlashcardExportLog).where(FlashcardExportLog.user_id == user_id)).all()
    for log in export_logs:
        session.delete(log)

    # 6c. GrammarBreakdownUsageLog (quota log for grammar breakdowns)
    usage_logs = session.exec(
        select(GrammarBreakdownUsageLog).where(GrammarBreakdownUsageLog.user_id == user_id)
    ).all()
    for log in usage_logs:
        session.delete(log)

    # 7. Concepts owned by user: only delete if no other user has a UserLemmaScript for its lemmas
    from app.services.concept_service import delete_concept_owned_resources_only

    concepts = session.exec(select(Concept).where(Concept.user_id == user_id)).all()
    for concept in concepts:
        lemmas = session.exec(select(Lemma).where(Lemma.concept_id == concept.id)).all()
        lemma_ids = [l.id for l in lemmas]
        if not lemma_ids:
            delete_concept_owned_resources_only(session, concept.id)
            continue
        other_user_lemma = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.lemma_id.in_(lemma_ids),  # type: ignore
                UserLemmaScript.user_id != user_id,
            )
        ).first()
        if other_user_lemma is None:
            delete_concept_owned_resources_only(session, concept.id)

    # 8. UserAuthIdentity
    identities = session.exec(select(UserAuthIdentity).where(UserAuthIdentity.user_id == user_id)).all()
    for identity in identities:
        session.delete(identity)

    # 8b. UserDeviceToken (push tokens)
    device_tokens = session.exec(select(UserDeviceToken).where(UserDeviceToken.user_id == user_id)).all()
    for dt in device_tokens:
        session.delete(dt)

    # 8c. Subscription (subscriptions referencing this user)
    subscriptions = session.exec(select(Subscription).where(Subscription.user_id == user_id)).all()
    for sub in subscriptions:
        session.delete(sub)

    # 8d. Trophy (leaderboard trophies for this user)
    trophies = session.exec(select(Trophy).where(Trophy.user_id == user_id)).all()
    for trophy in trophies:
        session.delete(trophy)

    # 9. User
    session.delete(user)

    session.commit()
    logger.info(f"Deleted user account and all associated data for user_id={user_id}")

    if firebase_uid:
        from app.services.firebase_auth import delete_firebase_user

        delete_firebase_user(firebase_uid)


def delete_all_user_data_keep_account(session: Session, user_id: int) -> None:
    """
    Delete all data owned by or tied to the user but keep the user account.
    Single transaction (one commit at end). Does not delete User or UserAuthIdentity.
    """
    from app.services.concept_service import delete_concept_and_associated_resources_no_commit
    from app.services.image_service import delete_user_image_file

    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    # 1. Exercises (via user's user_lemma_script rows)
    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    user_lemma_script_ids = [ul.id for ul in user_lemma_scripts]
    if user_lemma_script_ids:
        exercises = session.exec(
            select(Exercise).where(Exercise.user_lemma_script_id.in_(user_lemma_script_ids))  # type: ignore
        ).all()
        for exercise in exercises:
            session.delete(exercise)

    # 2. UserLemmaScript rows
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    # 3. Lessons
    lessons = session.exec(select(Lesson).where(Lesson.user_id == user_id)).all()
    for lesson in lessons:
        session.delete(lesson)

    # 4. UserNotifications (recipient or actor)
    notifications = session.exec(
        select(UserNotification).where(
            (UserNotification.user_id == user_id) | (UserNotification.actor_user_id == user_id)
        )
    ).all()
    for notif in notifications:
        session.delete(notif)

    # 5. ConceptCreationLog
    logs = session.exec(select(ConceptCreationLog).where(ConceptCreationLog.user_id == user_id)).all()
    for log in logs:
        session.delete(log)

    # 5b. FlashcardExportLog
    export_logs = session.exec(select(FlashcardExportLog).where(FlashcardExportLog.user_id == user_id)).all()
    for log in export_logs:
        session.delete(log)

    # 6. Concepts owned by user (and their lemmas, images, concept_topic, user_lemma_script rows on those lemmas)
    concepts = session.exec(select(Concept).where(Concept.user_id == user_id)).all()
    for concept in concepts:
        delete_concept_and_associated_resources_no_commit(session, concept.id)

    # 7. Topics: delete topics where this user is the only owner; then remove all UserTopic for user
    owned_topic_ids = [
        ut.topic_id
        for ut in session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user_id,
                UserTopic.owner == True,  # noqa: E712
            )
        ).all()
    ]
    for topic_id in owned_topic_ids:
        other_owner = session.exec(
            select(UserTopic).where(
                UserTopic.topic_id == topic_id,
                UserTopic.owner == True,  # noqa: E712
                UserTopic.user_id != user_id,
            )
        ).first()
        if other_owner is None:
            concept_topics = session.exec(
                select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
            ).all()
            for ct in concept_topics:
                session.delete(ct)
            user_topics_for_topic = session.exec(
                select(UserTopic).where(UserTopic.topic_id == topic_id)
            ).all()
            for ut in user_topics_for_topic:
                session.delete(ut)
            topic = session.get(Topic, topic_id)
            if topic:
                session.delete(topic)

    # Remove all UserTopic rows for this user (subscriptions and ownership links)
    user_topics = session.exec(select(UserTopic).where(UserTopic.user_id == user_id)).all()
    for ut in user_topics:
        session.delete(ut)

    # 8. Profile: delete profile image file and clear profile fields
    if user.image_url:
        delete_user_image_file(user.image_url)
    user.full_name = None
    user.image_url = None
    session.add(user)

    session.commit()
    logger.info(f"Deleted all user data (kept account) for user_id={user_id}")


def get_all_users(session: Session) -> List[User]:
    """
    Get all users.
    
    Args:
        session: Database session
    
    Returns:
        List of all users
    """
    return session.exec(select(User)).all()


def get_all_users_sorted_by_username(session: Session) -> List[User]:
    """
    Get all users sorted by username.
    
    Args:
        session: Database session
    
    Returns:
        List of all users sorted by username
    """
    return session.exec(select(User).order_by(User.username)).all()  # type: ignore[attr-defined]


def get_users_by_ids(session: Session, user_ids: List[int]) -> List[User]:
    """
    Get users by their IDs.
    
    Args:
        session: Database session
        user_ids: List of user IDs
    
    Returns:
        List of users
    """
    if not user_ids:
        return []
    return session.exec(select(User).where(User.id.in_(user_ids))).all()  # type: ignore[attr-defined]


def get_user_stats_data(session: Session) -> Tuple[List, List]:
    """
    Get user statistics data (lemma counts and words) for all users.
    
    Args:
        session: Database session
    
    Returns:
        Tuple of (stats_results, words_results) where:
        - stats_results: List of (user_id, language_code, lemma_count) tuples
        - words_results: List of (user_id, language_code, term) tuples
    """
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
    default_text_subquery = build_default_script_text_subquery()
    
    # Query: Get lemma counts per user and language
    stats_query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label('lemma_count')
        )
        .select_from(lemma_alias)
        .join(
            user_lemma_alias,
            user_lemma_alias.lemma_id == lemma_alias.id
        )
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .group_by(user_lemma_alias.user_id, lemma_alias.language_code)
    )
    
    stats_results = session.exec(stats_query).all()
    
    # Get all lemma terms for all users in a single query
    words_query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            default_text_subquery.c.default_text.label("term")
        )
        .select_from(lemma_alias)
        .join(
            user_lemma_alias,
            user_lemma_alias.lemma_id == lemma_alias.id
        )
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
    )
    
    words_results = session.exec(words_query).all()
    
    return list(stats_results), list(words_results)


def process_user_stats(
    session: Session,
    users: List[User],
    stats_results: List,
    words_results: List
) -> List[UserWithStatsResponse]:
    """
    Process user statistics and build UserWithStatsResponse objects.
    
    Args:
        session: Database session (for subscription lookup)
        users: List of User objects
        stats_results: List of (user_id, language_code, lemma_count) tuples
        words_results: List of (user_id, language_code, term) tuples
    
    Returns:
        List of UserWithStatsResponse objects
    """
    from app.schemas.auth import UserResponse

    subscriber_ids = get_subscriber_user_ids(session, [u.id for u in users])
    
    # Process words: split terms and count distinct words per user and language
    words_by_user_language: dict[tuple[int, str], set] = defaultdict(set)
    
    for row in words_results:
        user_id = row.user_id
        lang_code = row.language_code
        term = row.term
        
        # Split term by spaces and apostrophes
        words = re.split(r"[\s']+", term)
        
        # Add non-empty words (lowercased) to the set for this user/language
        for word in words:
            word_trimmed = word.strip().lower()
            if word_trimmed:
                words_by_user_language[(user_id, lang_code)].add(word_trimmed)
    
    # Group stats by user
    stats_by_user: dict[int, list] = defaultdict(list)
    for row in stats_results:
        stats_by_user[row.user_id].append(row)
    
    # Build responses for all users
    users_with_stats = []
    
    for user in users:
        stats_results_for_user = stats_by_user.get(user.id, [])
        
        # Build language stats
        language_stats = []
        total_words = 0
        top_language: Optional[str] = None
        top_language_words = 0
        top_language_lemmas = 0
        
        for row in stats_results_for_user:
            lang_code = row.language_code
            lemma_count = row.lemma_count or 0
            words_count = len(words_by_user_language.get((user.id, lang_code), set()))
            total_words += words_count
            
            language_stats.append(
                UserLanguageStat(
                    language_code=lang_code,
                    lemma_count=lemma_count,
                    unique_words_count=words_count
                )
            )
            
            # Track top language (language with most words)
            if words_count > top_language_words:
                top_language = lang_code
                top_language_words = words_count
                top_language_lemmas = lemma_count
        
        # Create user response
        user_response = UserResponse(
            id=user.id,
            username=user.username,
            email=user.email,
            lang_native=user.lang_native,
            lang_learning=user.lang_learning,
            created_at=user.created_at.isoformat(),
            full_name=user.full_name,
            image_url=user.image_url,
            leitner_interval_start=user.leitner_interval_start,
            daily_goal=user.daily_goal,
            is_subscriber=user.id in subscriber_ids,
            is_admin=user.is_admin,
            timezone=user.timezone,
        )
        
        users_with_stats.append(
            UserWithStatsResponse(
                user=user_response,
                top_language=top_language,
                top_language_lemma_count=top_language_lemmas,
                top_language_words_count=top_language_words,
                total_words_learned=total_words,
                language_stats=language_stats
            )
        )
    
    # Sort by total words learned (descending)
    users_with_stats.sort(key=lambda x: x.total_words_learned, reverse=True)
    
    return users_with_stats


def get_cards_made_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """
    Get leaderboard data for cards made (concepts created).
    
    Args:
        session: Database session
        time_frame_start: Optional start datetime for time frame filter
        language_filter: Optional list of language codes to filter by
        time_frame_end: Optional end datetime (exclusive); if None, no upper bound (running period)
    
    Returns:
        List of (user_id, count) tuples
    """
    # Build query to count concepts per user
    # If language filter is provided, we need to join with Lemma to filter by language
    if language_filter:
        lemma_alias = aliased(Lemma)
        query = (
            select(
                Concept.user_id,
                func.count(func.distinct(Concept.id)).label('count')
            )
            .join(lemma_alias, Concept.id == lemma_alias.concept_id)  # type: ignore[attr-defined]
            .join(User, Concept.user_id == User.id)
            .where(
                Concept.user_id.isnot(None),  # type: ignore[attr-defined]
                lemma_alias.language_code.in_(language_filter),  # type: ignore[attr-defined]
            )
            .group_by(Concept.user_id)
        )
    else:
        query = (
            select(
                Concept.user_id,
                func.count(Concept.id).label('count')
            )
            .join(User, Concept.user_id == User.id)
            .where(
                Concept.user_id.isnot(None),  # type: ignore[attr-defined]
            )
            .group_by(Concept.user_id)
        )
    
    # Apply time frame filter when a start date is set (week/month/year)
    if time_frame_start is not None:
        query = query.where(Concept.created_at >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Concept.created_at < time_frame_end)  # type: ignore[attr-defined]
    
    # Execute query to get counts
    results = session.exec(query).all()
    
    # Return as list of tuples
    return [(row.user_id, row.count) for row in results]


def get_cards_learned_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """
    Get leaderboard data for cards learned (unique cards per user in the time frame, all languages summed).

    Counts distinct user_lemma_script_id (cards) per user that had at least one exercise in the time frame,
    not the number of exercises.

    Args:
        session: Database session
        time_frame_start: Optional start datetime for time frame filter
        language_filter: Optional list of language codes to filter by
        time_frame_end: Optional end datetime (exclusive); if None, no upper bound (running period)

    Returns:
        List of (user_id, count) tuples
    """
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)

    query = (
        select(
            user_lemma_alias.user_id,
            func.count(func.distinct(Exercise.user_lemma_script_id)).label("count"),
        )
        .select_from(Exercise)
        .join(user_lemma_alias, Exercise.user_lemma_script_id == user_lemma_alias.id)  # type: ignore[attr-defined]
        .join(User, user_lemma_alias.user_id == User.id)
    )

    if language_filter:
        query = query.join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id).where(  # type: ignore[attr-defined]
            lemma_alias.language_code.in_(language_filter)  # type: ignore[attr-defined]
        )

    # Learning = bins 1-9 only (exclude graduated)
    query = query.where(
        user_lemma_alias.leitner_bin >= 1,
        user_lemma_alias.leitner_bin < 10,
    )

    if time_frame_start is not None:
        query = query.where(Exercise.start_time >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Exercise.start_time < time_frame_end)  # type: ignore[attr-defined]

    query = query.group_by(user_lemma_alias.user_id)  # type: ignore[attr-defined]

    results = session.exec(query).all()

    return [(row.user_id, row.count) for row in results]


def get_graduated_in_period_leaderboard_data(
    session: Session,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
) -> List[Tuple[int, int]]:
    """
    Get leaderboard data for cards graduated in a period (graduated_at in [period_start, period_end]).

    Args:
        session: Database session
        period_start: Start of period (inclusive)
        period_end: End of period (exclusive, or inclusive depending on convention; we use inclusive for graduated_at)
        language_filter: Optional list of language codes to filter by

    Returns:
        List of (user_id, count) tuples
    """
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)

    query = (
        select(
            user_lemma_alias.user_id,
            func.count(func.distinct(user_lemma_alias.id)).label("count"),
        )
        .select_from(user_lemma_alias)
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .join(User, user_lemma_alias.user_id == User.id)
        .where(
            user_lemma_alias.graduated_at.isnot(None),
            user_lemma_alias.graduated_at >= period_start,
            user_lemma_alias.graduated_at < period_end,
        )
    )

    if language_filter:
        query = query.where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]

    query = query.group_by(user_lemma_alias.user_id)  # type: ignore[attr-defined]

    results = session.exec(query).all()

    return [(row.user_id, row.count) for row in results]


def get_graduated_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """
    Get leaderboard data for graduated in the given time frame (running week/month/year).
    Counts cards that graduated (graduated_at) in [time_frame_start, time_frame_end).
    If time_frame_end is None, uses now (running period).

    Args:
        session: Database session
        time_frame_start: Start datetime for the period
        language_filter: Optional list of language codes to filter by
        time_frame_end: End of period; if None, use utcnow (running period)

    Returns:
        List of (user_id, count) tuples
    """
    if time_frame_start is None:
        return []
    end = time_frame_end if time_frame_end is not None else datetime.now(timezone.utc)
    return get_graduated_in_period_leaderboard_data(session, time_frame_start, end, language_filter)


def _get_cards_made_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Return concept counts per user and lemma language for a closed period."""
    lemma_alias = aliased(Lemma)
    query = (
        select(
            Concept.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(Concept.id)).label("count"),
        )
        .join(lemma_alias, Concept.id == lemma_alias.concept_id)  # type: ignore[attr-defined]
        .where(
            Concept.user_id.isnot(None),  # type: ignore[attr-defined]
            Concept.created_at >= period_start,  # type: ignore[attr-defined]
            Concept.created_at < period_end,  # type: ignore[attr-defined]
        )
        .group_by(Concept.user_id, lemma_alias.language_code)
    )
    results = session.exec(query).all()
    return [(int(row[0]), str(row[1]), int(row[2])) for row in results]


def _get_cards_learned_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Return learned-card counts per user and language for a closed period."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(Exercise.user_lemma_script_id)).label("count"),
        )
        .select_from(Exercise)
        .join(user_lemma_alias, Exercise.user_lemma_script_id == user_lemma_alias.id)  # type: ignore[attr-defined]
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .where(
            user_lemma_alias.leitner_bin >= 1,
            user_lemma_alias.leitner_bin < 10,
            Exercise.start_time >= period_start,  # type: ignore[attr-defined]
            Exercise.start_time < period_end,  # type: ignore[attr-defined]
        )
        .group_by(user_lemma_alias.user_id, lemma_alias.language_code)  # type: ignore[attr-defined]
    )
    results = session.exec(query).all()
    return [(int(row[0]), str(row[1]), int(row[2])) for row in results]


def _get_graduated_in_period_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Return graduated-card counts per user and language for a closed period."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label("count"),
        )
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .where(
            user_lemma_alias.graduated_at.isnot(None),
            user_lemma_alias.graduated_at >= period_start,
            user_lemma_alias.graduated_at < period_end,
        )
        .group_by(user_lemma_alias.user_id, lemma_alias.language_code)  # type: ignore[attr-defined]
    )
    results = session.exec(query).all()
    return [(int(row[0]), str(row[1]), int(row[2])) for row in results]


def get_trophies_for_user(session: Session, user_id: int) -> List[Trophy]:
    """Return trophies for a user, ordered: period (year, month, week), then category (graduate, learn, write), then period_start desc."""
    rows = session.exec(select(Trophy).where(Trophy.user_id == user_id)).all()
    _PERIOD_ORDER = {"year": 0, "month": 1, "week": 2}
    _CATEGORY_ORDER = {"graduate": 0, "learn": 1, "write": 2}
    rows.sort(
        key=lambda t: (
            _PERIOD_ORDER.get(t.period_type, 99),
            _CATEGORY_ORDER.get(t.category, 99),
            -(t.period_start.timestamp() if t.period_start.tzinfo else t.period_start.replace(tzinfo=timezone.utc).timestamp()),
        )
    )
    return list(rows)


def clear_all_trophies(session: Session) -> None:
    """Delete all trophy rows and reset every user's trophy_*_count to 0. Use before ad-hoc backfill."""
    # Remove notifications that reference trophies (FK from user_notification.trophy_id -> trophy.id)
    session.exec(delete(UserNotification).where(UserNotification.trophy_id.isnot(None)))
    session.exec(delete(Trophy))
    session.exec(update(User).values(trophy_write_count=0, trophy_learn_count=0, trophy_graduate_count=0))
    session.commit()
    logger.info("Cleared all trophies and reset user trophy counts")


def get_period_end(period_type: str, period_start: datetime) -> datetime:
    """Return the exclusive end datetime for a period (week/month/year)."""
    if period_type == "week":
        return period_start + timedelta(days=7)
    if period_type == "month":
        if period_start.month == 12:
            return period_start.replace(year=period_start.year + 1, month=1, day=1)
        return period_start.replace(month=period_start.month + 1, day=1)
    if period_type == "year":
        return period_start.replace(year=period_start.year + 1, month=1, day=1)
    raise ValueError(f"Unknown period_type: {period_type}")


def award_trophies_for_period(
    session: Session,
    period_type: str,
    period_start: datetime,
    send_notifications: bool = True,
    send_push: bool = True,
) -> int:
    """
    Award trophies for the given period: top 3 per category per ranking language bucket.
    All users (free and premium) can appear on leaderboards and earn trophies.
    No "all languages" trophies; every trophy has a language_code.
    Idempotent: upsert only; never delete or revoke. Returns number of trophy rows written (insert or update).
    Notification/push side effects can be disabled for historical backfills.
    """
    period_end = get_period_end(period_type, period_start)
    categories = [
        ("write", _get_cards_made_leaderboard_data_by_language(session, period_start, period_end)),
        ("learn", _get_cards_learned_leaderboard_data_by_language(session, period_start, period_end)),
        ("graduate", _get_graduated_in_period_leaderboard_data_by_language(session, period_start, period_end)),
    ]
    user_ids = set()
    for _, data in categories:
        for uid, _, count in data:
            if count > 0:
                user_ids.add(uid)
    if not user_ids:
        return 0
    users = {u.id: u for u in session.exec(select(User).where(User.id.in_(user_ids))).all()}
    written = 0
    for category, data in categories:
        # All users with count > 0 can earn trophies (top 3 per language)
        rows = [(uid, lang_code, count) for uid, lang_code, count in data if uid in users and count > 0 and lang_code]

        # Group by ranking language and award top 3 in each language bucket.
        by_lang: Dict[str, List[Tuple[int, int]]] = defaultdict(list)
        for uid, lang_code, count in rows:
            by_lang[lang_code].append((uid, count))
        for lang_code, lang_rows in by_lang.items():
            lang_rows.sort(key=lambda x: x[1], reverse=True)
            top3 = lang_rows[:3]
            user_ids_in_lang = [user_id for user_id, _ in top3]
            existing_rows = session.exec(
                select(Trophy).where(
                    Trophy.user_id.in_(user_ids_in_lang),  # type: ignore[attr-defined]
                    Trophy.category == category,
                    Trophy.period_type == period_type,
                    Trophy.period_start == period_start,
                    Trophy.language_code == lang_code,
                )
            ).all()
            existing_by_user = {t.user_id: t for t in existing_rows}
            for rank, (user_id, _) in enumerate(top3, start=1):
                user = users[user_id]
                existing = existing_by_user.get(user_id)
                if existing:
                    existing.rank = rank
                    session.add(existing)
                else:
                    trophy = Trophy(
                        user_id=user_id,
                        category=category,
                        period_type=period_type,
                        period_start=period_start,
                        rank=rank,
                        language_code=lang_code,
                    )
                    session.add(trophy)
                    if send_notifications or send_push:
                        session.flush()  # so trophy.id is set for notification/push payload
                    if send_notifications:
                        session.add(
                            UserNotification(
                                user_id=user_id,
                                type=UserNotificationType.TROPHY_AWARDED,
                                trophy_id=trophy.id,
                            )
                        )
                    if category == "write":
                        user.trophy_write_count += 1
                    elif category == "learn":
                        user.trophy_learn_count += 1
                    else:
                        user.trophy_graduate_count += 1
                    session.add(user)
                    if send_push:
                        send_trophy_awarded_push(session, user_id, trophy.id, category, period_type)
                written += 1
    session.commit()
    return written

