"""
Destructive user-data operations.

Three flavors:
- :func:`delete_user_data` — wipes practice data only (exercises, user-lemma
  scripts, lessons), keeps the account and shared resources.
- :func:`delete_user_account` — full account removal; concepts and lemmas are
  kept, with creator/audit user FKs cleared first.
- :func:`delete_all_user_data_keep_account` — wipes everything *but* the
  account itself; used by the "reset my data" flow.

Concept-deletion routines are imported lazily to avoid an import cycle with
:mod:`app.services.concept_service`.
"""
from __future__ import annotations

import logging
from datetime import datetime
from typing import Any, Dict, List

from sqlalchemy import delete, or_, update
from sqlmodel import Session, select

from app.models.enums import TopicShareStatus
from app.models.models import (
    Concept,
    ConceptCreationLog,
    ConceptTopic,
    ContentReport,
    Exercise,
    FlashcardExportLog,
    AiImageCaptionUsageLog,
    Lemma,
    Lesson,
    Subscription,
    Topic,
    Trophy,
    User,
    UserAuthIdentity,
    UserDeviceToken,
    UserGrammar,
    UserGrammarReadEvent,
    UserNotification,
    UserTopic,
    UserUser,
)
from app.models.user_lemma_script import UserLemmaScript

logger = logging.getLogger(__name__)


def _cancel_pending_shares_requested_by(session: Session, user_id: int) -> None:
    """Cancel outbound pending topic invites before clearing requester FKs.

    Pending co-owner rows already have ``owner=True``. If we only null
    ``share_requested_by_user_id``, ACL treats the invitee as a direct owner.
    """
    pending = session.exec(
        select(UserTopic).where(
            UserTopic.share_requested_by_user_id == user_id,
            UserTopic.share_status == TopicShareStatus.PENDING.value,
        )
    ).all()
    now = datetime.utcnow()
    for user_topic in pending:
        user_topic.shared = False
        user_topic.owner = False
        user_topic.share_status = TopicShareStatus.CANCELLED.value
        user_topic.share_responded_at = now
        session.add(user_topic)
    if pending:
        session.flush()


def _delete_user_lessons_and_linked_exercises(session: Session, user_id: int) -> List[Lesson]:
    """Delete every exercise on the user's lessons, then return those lessons.

    Concept/lemma deletion may null ``Exercise.user_lemma_script_id`` while
    keeping the row on the lesson. Progress cleanup must delete by lesson id,
    not only via remaining UserLemmaScript rows, or lesson deletes fail on the
    required ``exercise.lesson_id`` FK.
    """
    lessons = session.exec(select(Lesson).where(Lesson.user_id == user_id)).all()
    lesson_ids = [lesson.id for lesson in lessons if lesson.id is not None]
    if lesson_ids:
        for exercise in session.exec(
            select(Exercise).where(Exercise.lesson_id.in_(lesson_ids))  # type: ignore[attr-defined]
        ).all():
            session.delete(exercise)
    return list(lessons)


def _detach_user_from_shared_content(session: Session, user_id: int) -> None:
    """Clear user FKs on shared UGC so the account row can be deleted.

    Concepts and lemmas are retained for other learners; only personal rows
    (progress, logs, reports filed by this user, etc.) are removed elsewhere.
    """
    _cancel_pending_shares_requested_by(session, user_id)
    session.exec(
        update(Concept)
        .where(Concept.updated_by_user_id == user_id)
        .values(updated_by_user_id=None)
    )
    session.exec(
        update(Concept).where(Concept.user_id == user_id).values(user_id=None)
    )
    session.exec(
        update(Lemma)
        .where(Lemma.updated_by_user_id == user_id)
        .values(updated_by_user_id=None)
    )
    session.exec(
        update(UserTopic)
        .where(UserTopic.share_requested_by_user_id == user_id)
        .values(share_requested_by_user_id=None)
    )
    session.flush()


def _delete_content_reports_for_user(session: Session, user_id: int) -> None:
    """Remove moderation rows that reference this user (owned_by is NOT NULL in DB).

    Uses a bulk DELETE and flush so SQLAlchemy never tries to SET NULL on
    owned_by_user_id when the user row is deleted later.
    """
    session.exec(
        delete(ContentReport).where(
            (ContentReport.reported_by_user_id == user_id)
            | (ContentReport.owned_by_user_id == user_id)
            | (ContentReport.reported_user_id == user_id)
        )
    )
    session.flush()


def delete_user_data(session: Session, user_id: int) -> Dict[str, Any]:
    """Delete a user's exercises, ``UserLemmaScript`` rows, and lessons.

    Order respects FK constraints: exercises first, then user-lemma scripts,
    then lessons. Commits at the end and returns counts.
    """
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    lessons = session.exec(select(Lesson).where(Lesson.user_id == user_id)).all()
    lesson_ids = [lesson.id for lesson in lessons if lesson.id is not None]
    exercises_deleted = 0
    if lesson_ids:
        exercises = session.exec(
            select(Exercise).where(Exercise.lesson_id.in_(lesson_ids))  # type: ignore[attr-defined]
        ).all()
        exercises_deleted = len(exercises)
        for exercise in exercises:
            session.delete(exercise)

    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    user_lemma_scripts_deleted = len(user_lemma_scripts)
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    lessons_deleted = len(lessons)
    for lesson in lessons:
        session.delete(lesson)

    session.commit()

    logger.info(
        f"Deleted user data for user {user_id}: "
        f"{exercises_deleted} exercises, "
        f"{user_lemma_scripts_deleted} user_lemma_script rows, "
        f"{lessons_deleted} lessons"
    )

    return {
        "exercises_deleted": exercises_deleted,
        "user_lemma_scripts_deleted": user_lemma_scripts_deleted,
        "lessons_deleted": lessons_deleted,
    }


def delete_user_account(session: Session, user_id: int) -> None:
    """Permanently delete a user and everything tied to them.

    Does not delete concepts or lemmas; other users' progress on those cards is
    preserved. One transaction; one commit at the end.
    """
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    firebase_uid = (user.firebase_uid or "").strip() or None

    # Must run before detaching/deleting user: owned_by_user_id is NOT NULL in Postgres.
    _delete_content_reports_for_user(session, user_id)
    _detach_user_from_shared_content(session, user_id)

    lessons = _delete_user_lessons_and_linked_exercises(session, user_id)

    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    for lesson in lessons:
        session.delete(lesson)

    for ut in session.exec(
        select(UserTopic).where(UserTopic.user_id == user_id)
    ).all():
        session.delete(ut)

    for notif in session.exec(
        select(UserNotification).where(
            (UserNotification.user_id == user_id)
            | (UserNotification.actor_user_id == user_id)
        )
    ).all():
        session.delete(notif)

    for log in session.exec(
        select(ConceptCreationLog).where(ConceptCreationLog.user_id == user_id)
    ).all():
        session.delete(log)

    for log in session.exec(
        select(FlashcardExportLog).where(FlashcardExportLog.user_id == user_id)
    ).all():
        session.delete(log)

    for log in session.exec(
        select(AiImageCaptionUsageLog).where(
            AiImageCaptionUsageLog.user_id == user_id
        )
    ).all():
        session.delete(log)

    for row in session.exec(
        select(UserGrammar).where(UserGrammar.user_id == user_id)
    ).all():
        session.delete(row)

    for row in session.exec(
        select(UserGrammarReadEvent).where(UserGrammarReadEvent.user_id == user_id)
    ).all():
        session.delete(row)

    for row in session.exec(
        select(UserUser).where(
            (UserUser.user_id1 == user_id)
            | (UserUser.user_id2 == user_id)
            | (UserUser.action_user_id == user_id)
        )
    ).all():
        session.delete(row)

    for identity in session.exec(
        select(UserAuthIdentity).where(UserAuthIdentity.user_id == user_id)
    ).all():
        session.delete(identity)

    for dt in session.exec(
        select(UserDeviceToken).where(UserDeviceToken.user_id == user_id)
    ).all():
        session.delete(dt)

    for sub in session.exec(
        select(Subscription).where(Subscription.user_id == user_id)
    ).all():
        session.delete(sub)

    for trophy in session.exec(
        select(Trophy).where(Trophy.user_id == user_id)
    ).all():
        session.delete(trophy)

    session.delete(user)

    session.commit()
    logger.info(
        f"Deleted user account and all associated data for user_id={user_id}"
    )

    if firebase_uid:
        from app.services.firebase_auth import delete_firebase_user

        delete_firebase_user(firebase_uid)


def delete_all_user_data_keep_account(session: Session, user_id: int) -> None:
    """Delete everything tied to the user except the account itself.

    Used by the "reset my data" flow. Single transaction.
    """
    from app.services.concept_service import (
        delete_concept_and_associated_resources_no_commit,
    )
    from app.services.image_service import delete_user_image_file

    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    # Cancel outbound pending invites before topic ownership checks / cleanup.
    _cancel_pending_shares_requested_by(session, user_id)

    lessons = _delete_user_lessons_and_linked_exercises(session, user_id)

    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    for lesson in lessons:
        session.delete(lesson)

    for notif in session.exec(
        select(UserNotification).where(
            (UserNotification.user_id == user_id)
            | (UserNotification.actor_user_id == user_id)
        )
    ).all():
        session.delete(notif)

    for log in session.exec(
        select(ConceptCreationLog).where(ConceptCreationLog.user_id == user_id)
    ).all():
        session.delete(log)

    for log in session.exec(
        select(FlashcardExportLog).where(FlashcardExportLog.user_id == user_id)
    ).all():
        session.delete(log)

    for concept in session.exec(
        select(Concept).where(Concept.user_id == user_id)
    ).all():
        delete_concept_and_associated_resources_no_commit(session, concept.id)

    # Topics: delete topics where this user is the only *effective* owner; then
    # remove all UserTopic for user. Pending invites must not block cleanup or
    # inherit the topic.
    owned_topic_ids = [
        ut.topic_id
        for ut in session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user_id,
                UserTopic.owner == True,  # noqa: E712
                or_(
                    UserTopic.share_status == TopicShareStatus.NONE.value,
                    UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                ),
            )
        ).all()
    ]
    for topic_id in owned_topic_ids:
        other_owner = session.exec(
            select(UserTopic).where(
                UserTopic.topic_id == topic_id,
                UserTopic.owner == True,  # noqa: E712
                UserTopic.user_id != user_id,
                or_(
                    UserTopic.share_status == TopicShareStatus.NONE.value,
                    UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                ),
            )
        ).first()
        if other_owner is None:
            for ct in session.exec(
                select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
            ).all():
                session.delete(ct)
            for ut in session.exec(
                select(UserTopic).where(UserTopic.topic_id == topic_id)
            ).all():
                session.delete(ut)
            topic = session.get(Topic, topic_id)
            if topic:
                session.delete(topic)

    for ut in session.exec(
        select(UserTopic).where(UserTopic.user_id == user_id)
    ).all():
        session.delete(ut)

    if user.image_url:
        delete_user_image_file(user.image_url)
    user.full_name = None
    user.image_url = None
    session.add(user)

    session.commit()
    logger.info(f"Deleted all user data (kept account) for user_id={user_id}")
