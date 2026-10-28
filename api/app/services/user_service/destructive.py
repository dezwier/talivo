"""
Destructive user-data operations.

Four flavors:
- :func:`delete_user_data` — wipes practice data only (exercises, user-lemma
  scripts, lessons), keeps the account and shared resources.
- :func:`delete_user_lemma_progress_for_language` — wipes ``UserLemmaScript``
  rows (and their exercises) for one user and one language only.
- :func:`delete_user_account` — full account removal; concepts and lemmas are
  kept, with creator/audit user FKs cleared first.
- :func:`delete_all_user_data_keep_account` — wipes everything *but* the
  account itself; used by the "reset my data" flow.

Concept-deletion routines are imported lazily to avoid an import cycle with
:mod:`app.services.concept_service`.
"""
from __future__ import annotations

import logging
from typing import Any, Dict

from sqlalchemy import delete, or_, update
from sqlmodel import Session, select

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


def _detach_user_from_shared_content(session: Session, user_id: int) -> None:
    """Clear user FKs on shared UGC so the account row can be deleted.

    Concepts and lemmas are retained for other learners; only personal rows
    (progress, logs, reports filed by this user, etc.) are removed elsewhere.
    """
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


def _delete_user_exercises(
    session: Session,
    user_id: int,
    user_lemma_script_ids: list[int],
) -> int:
    """Delete exercises owned by this user's lessons or remaining progress rows.

    Deleting a concept or lemma nulls ``exercise.user_lemma_script_id`` and
    drops the progress row, but the exercise stays attached to ``lesson.id``.
    Lesson deletion then violates ``exercise_lesson_id_fkey`` on Postgres
    unless those orphans are removed by lesson as well.
    """
    lessons = session.exec(
        select(Lesson).where(Lesson.user_id == user_id)
    ).all()
    lesson_ids = [lesson.id for lesson in lessons if lesson.id is not None]
    filters = []
    if user_lemma_script_ids:
        filters.append(
            Exercise.user_lemma_script_id.in_(user_lemma_script_ids)  # type: ignore[attr-defined]
        )
    if lesson_ids:
        filters.append(Exercise.lesson_id.in_(lesson_ids))  # type: ignore[attr-defined]
    if not filters:
        return 0
    exercises = session.exec(select(Exercise).where(or_(*filters))).all()
    for exercise in exercises:
        session.delete(exercise)
    return len(exercises)


def delete_user_data(session: Session, user_id: int) -> Dict[str, Any]:
    """Delete a user's exercises, ``UserLemmaScript`` rows, and lessons.

    Order respects FK constraints: exercises first, then user-lemma scripts,
    then lessons. Commits at the end and returns counts.
    """
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()

    user_lemma_script_ids = [ul.id for ul in user_lemma_scripts if ul.id is not None]

    exercises_deleted = _delete_user_exercises(
        session, user_id, user_lemma_script_ids
    )

    user_lemma_scripts_deleted = len(user_lemma_scripts)
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    lessons = session.exec(
        select(Lesson).where(Lesson.user_id == user_id)
    ).all()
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


def delete_user_lemma_progress_for_language(
    session: Session,
    user_id: int,
    language_code: str,
) -> Dict[str, Any]:
    """Delete ``UserLemmaScript`` rows (and their exercises) for one user+language.

    Shared lemmas, concepts, other languages, and other users' progress are kept.
    """
    language_code = (language_code or "").strip().lower()
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")
    if not language_code:
        raise ValueError("language_code is required")

    user_lemma_scripts = session.exec(
        select(UserLemmaScript)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .where(
            UserLemmaScript.user_id == user_id,
            Lemma.language_code == language_code,
        )
    ).all()

    user_lemma_script_ids = [ul.id for ul in user_lemma_scripts if ul.id is not None]

    exercises_deleted = 0
    if user_lemma_script_ids:
        exercises = session.exec(
            select(Exercise).where(
                Exercise.user_lemma_script_id.in_(user_lemma_script_ids)  # type: ignore[attr-defined]
            )
        ).all()
        exercises_deleted = len(exercises)
        for exercise in exercises:
            session.delete(exercise)

    user_lemma_scripts_deleted = len(user_lemma_scripts)
    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    from app.services.cefr_progress_service.xp_store import zero_skill_xp_for_language

    zero_skill_xp_for_language(
        session, user_id=user_id, language_code=language_code
    )

    session.commit()

    logger.info(
        "Deleted user lemma progress for user_id=%s language=%s: "
        "%s exercises, %s user_lemma_script rows",
        user_id,
        language_code,
        exercises_deleted,
        user_lemma_scripts_deleted,
    )

    return {
        "language_code": language_code,
        "exercises_deleted": exercises_deleted,
        "user_lemma_scripts_deleted": user_lemma_scripts_deleted,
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

    from app.services.conversation_service import delete_conversations_for_user

    delete_conversations_for_user(session, user_id)

    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    user_lemma_script_ids = [ul.id for ul in user_lemma_scripts if ul.id is not None]
    _delete_user_exercises(session, user_id, user_lemma_script_ids)

    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    for lesson in session.exec(
        select(Lesson).where(Lesson.user_id == user_id)
    ).all():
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

    from app.services.cefr_progress_service.xp_store import delete_skill_xp_for_user

    delete_skill_xp_for_user(session, user_id=user_id)

    session.delete(user)

    session.commit()
    logger.info(
        f"Deleted user account and all associated data for user_id={user_id}"
    )

    if firebase_uid:
        from app.services.auth_service.firebase import delete_firebase_user

        delete_firebase_user(firebase_uid)


def delete_all_user_data_keep_account(session: Session, user_id: int) -> None:
    """Delete everything tied to the user except the account itself.

    Used by the "reset my data" flow. Single transaction.
    """
    from app.services.concept_service import (
        delete_concept_and_associated_resources_no_commit,
    )
    from app.services.conversation_service import delete_conversations_for_user
    from app.services.image_service.service import delete_user_image_file

    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    from app.services.cefr_progress_service.xp_store import delete_skill_xp_for_user

    delete_skill_xp_for_user(session, user_id=user_id)

    delete_conversations_for_user(session, user_id)

    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    ).all()
    user_lemma_script_ids = [ul.id for ul in user_lemma_scripts if ul.id is not None]
    _delete_user_exercises(session, user_id, user_lemma_script_ids)

    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    for lesson in session.exec(
        select(Lesson).where(Lesson.user_id == user_id)
    ).all():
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

    # Topics: delete topics where this user is the only owner; then remove all UserTopic for user.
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
