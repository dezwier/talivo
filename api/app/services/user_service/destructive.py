"""
Destructive user-data operations.

Three flavors:
- :func:`delete_user_lemma_progress_for_language` — wipes ``UserLemmaScript``
  rows (and their exercises) for one user and one language only.
- :func:`delete_user_account` — full account removal; the user's own cards and decks
  go too, except those others use (kept, with creator/audit user FKs cleared).
- :func:`delete_all_user_data_keep_account` — wipes everything *but* the
  account itself; used by the "reset my data" flow.

Concept-deletion routines are imported lazily to avoid an import cycle with
:mod:`app.services.concept_service`.
"""
from __future__ import annotations

import logging
from typing import Any, Dict

from lfd_account import delete_user_after_rows
from sqlalchemy import update
from sqlmodel import Session, select

from app.core.llm import get_llm
from app.models.enums import TopicVisibility
from app.models.models import (
    AiImageCaptionUsageLog,
    Concept,
    ConceptCreationLog,
    ConceptTopic,
    Exercise,
    FlashcardExportLog,
    Lemma,
    Lesson,
    Subscription,
    TheoryCard,
    Topic,
    Trophy,
    User,
    UserCourse,
    UserSymbolCard,
    UserTheoryCard,
    UserTopic,
)
from app.models.user_lemma_script import UserLemmaScript
from app.services.flashcard_export_service.exports import delete_exports_for_user
from app.services.moderation import reports
from app.services.notification_service.inbox import inbox
from app.services.notification_service.push import device_tokens
from app.services.social import relationships
from app.services.symbol_service.reset import delete_symbol_cards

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


def _deck_seen_by_others(session: Session, topic: Topic, user_id: int) -> bool:
    """Public, or another user owns or follows it."""
    if topic.visibility == TopicVisibility.PUBLIC:
        return True
    return session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic.id, UserTopic.user_id != user_id)
    ).first() is not None


def _delete_content_reports_for_user(session: Session, user_id: int) -> None:
    """Remove reports by, about or owned by this user before the user row goes."""
    reports.delete_for_user(session, user_id)
    session.flush()


def _delete_learning_history(session: Session, user_id: int) -> None:
    """The user's lessons, their exercises and the progress per card (word, theory and symbol cards).

    Exercises are found through the lessons, not through the progress rows: an exercise on a
    card that was deleted since has no progress row left, and its lesson cannot go before it.
    """
    lesson_ids = select(Lesson.id).where(Lesson.user_id == user_id)
    for exercise in session.exec(
        select(Exercise).where(Exercise.lesson_id.in_(lesson_ids))  # type: ignore[attr-defined]
    ).all():
        session.delete(exercise)
    for model in (UserLemmaScript, UserTheoryCard, UserSymbolCard, UserCourse, Lesson):
        for row in session.exec(select(model).where(model.user_id == user_id)).all():
            session.delete(row)
    session.flush()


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

    # Theory cards of this learning language, their exercises first.
    theory_decks = session.exec(
        select(UserTheoryCard)
        .join(TheoryCard, TheoryCard.id == UserTheoryCard.theory_card_id)
        .where(
            UserTheoryCard.user_id == user_id,
            TheoryCard.learning_language_code == language_code,
        )
    ).all()
    theory_deck_ids = [d.id for d in theory_decks if d.id is not None]
    if theory_deck_ids:
        for exercise in session.exec(
            select(Exercise).where(
                Exercise.user_theory_card_id.in_(theory_deck_ids)  # type: ignore[attr-defined]
            )
        ).all():
            exercises_deleted += 1
            session.delete(exercise)
        session.flush()
    for deck in theory_decks:
        session.delete(deck)
    # Resetting a language restarts its Course: the generation pin goes too.
    for pin in session.exec(
        select(UserCourse).where(
            UserCourse.user_id == user_id, UserCourse.learning_language_code == language_code
        )
    ).all():
        session.delete(pin)
    # The symbols (script characters) of the language start over too.
    exercises_deleted += delete_symbol_cards(session, user_id=user_id, language=language_code)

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


def _delete_own_cards_and_decks(session: Session, user_id: int) -> None:
    """The user's own cards (with their images and audio) and decks go, except what others use:
    cards others learn or see in a deck, and decks that are public, followed or co-owned, stay
    for them, no longer the user's. The user's learning history must be gone already. No commit."""
    from app.services.concept_service import (
        delete_concept_and_associated_resources_no_commit,
    )
    from app.services.concept_service.usage import in_decks_seen_by_others, learned_by_others
    from app.services.topic_service.shared import delete_topic_rows

    # The user's cards go, except those others use: they stay for them, no longer the user's
    # (as when the account is deleted).
    own_ids = [
        cid for cid in session.exec(select(Concept.id).where(Concept.user_id == user_id)).all()
        if cid is not None
    ]
    shared_ids = learned_by_others(session, own_ids, user_id) | in_decks_seen_by_others(
        session, own_ids, user_id
    )
    if shared_ids:
        session.exec(
            update(Concept)
            .where(Concept.id.in_(shared_ids))  # type: ignore[union-attr]
            .values(user_id=None)
        )
    for concept_id in own_ids:
        if concept_id not in shared_ids:
            delete_concept_and_associated_resources_no_commit(session, concept_id)

    # Decks: those only this user owns go, unless public or followed by others (they keep them,
    # as when the account is deleted); then all of the user's deck rows.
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
            topic = session.get(Topic, topic_id)
            if topic and not _deck_seen_by_others(session, topic, user_id):
                delete_topic_rows(session, topic)


def delete_user_account(session: Session, user_id: int) -> None:
    """Permanently delete a user and everything tied to them.

    Their own cards and decks go with them (images and audio too), except those other
    users learn or see: those stay, with no creator. One transaction; one commit at the end.
    """
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    # Firebase last (lfd-account SPEC): if the rows fail, the sign-in stays and the user can retry.
    uid = user.firebase_uid
    # LLM cost rows stay (platform charts); who made them goes.
    get_llm().store.forget_user(user_id)
    from app.core.analytics import analytics

    analytics.forget(user_id)

    # Must run before detaching/deleting user: owned_by_user_id is NOT NULL in Postgres.
    _delete_content_reports_for_user(session, user_id)
    _delete_learning_history(session, user_id)
    # Before the detach below, which takes the user's name off every card that stays.
    _delete_own_cards_and_decks(session, user_id)
    _detach_user_from_shared_content(session, user_id)

    for ut in session.exec(
        select(UserTopic).where(UserTopic.user_id == user_id)
    ).all():
        session.delete(ut)

    inbox.delete_for_user(session, user_id)

    for log in session.exec(
        select(ConceptCreationLog).where(ConceptCreationLog.user_id == user_id)
    ).all():
        session.delete(log)

    delete_exports_for_user(session, user_id)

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

    relationships.delete_for_user(session, user_id)

    device_tokens.delete_for_user(session, user_id)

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
    delete_user_after_rows(uid)


def delete_all_user_data_keep_account(session: Session, user_id: int) -> None:
    """Delete everything tied to the user except the account itself.

    Used by the "reset my data" flow. Single transaction.
    """
    user = session.get(User, user_id)
    if not user:
        raise ValueError(f"User with id {user_id} not found")

    _delete_learning_history(session, user_id)

    inbox.delete_for_user(session, user_id)

    # The day's and week's allowance counters stay: a reset is not a way to get them again.
    delete_exports_for_user(session, user_id)

    _delete_own_cards_and_decks(session, user_id)

    for ut in session.exec(
        select(UserTopic).where(UserTopic.user_id == user_id)
    ).all():
        session.delete(ut)

    user.full_name = None
    user.avatar = None
    session.add(user)

    session.commit()
    logger.info(f"Deleted all user data (kept account) for user_id={user_id}")
