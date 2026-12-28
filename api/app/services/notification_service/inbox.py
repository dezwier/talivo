"""The in-app inbox on the shared lfd-notifications (learnfromdata/shared/notifications/SPEC.md).

Talivo adds topic, card and trophy fields per item, hides types the user turned off,
and sends the live cards-due count with the list.
"""
from __future__ import annotations

from lfd_notifications import Inbox
from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.enums import CardKind
from app.models.models import User
from app.models.topic import Topic
from app.models.trophy import Trophy
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.notification_service.due_cards_count import get_due_cards_by_kind
from app.services.notification_service.push import _get_unread_notification_badge_count, device_tokens


def _by_id(session: Session, model, ids: set) -> dict:
    if not ids:
        return {}
    return {row.id: row for row in session.exec(select(model).where(model.id.in_(ids))).all()}


def describe(session: Session, rows: list) -> list[dict]:
    """Topic name, card term and trophy details for each notification; for cards due, how many of
    each kind are due now (the app opens the subject that has them)."""
    topics = _by_id(session, Topic, {n.topic_id for n in rows if n.topic_id is not None})
    concepts = _by_id(session, Concept, {n.concept_id for n in rows if n.concept_id is not None})
    trophies = _by_id(session, Trophy, {n.trophy_id for n in rows if n.trophy_id is not None})
    due_rows = [n for n in rows if n.type == UserNotificationType.CARDS_DUE]
    due = get_due_cards_by_kind(session, due_rows[0].user_id) if due_rows else {}
    out = []
    for n in rows:
        cards_due = n.type == UserNotificationType.CARDS_DUE
        topic = topics.get(n.topic_id)
        concept = concepts.get(n.concept_id)
        trophy = trophies.get(n.trophy_id)
        out.append({
            "topic_id": n.topic_id,
            "topic_name": topic.name if topic else "",
            "title": "",
            "body": "",
            "concept_id": n.concept_id,
            "concept_term": concept.term if concept else "",
            "batch_count": n.batch_count,
            "trophy_id": n.trophy_id,
            "trophy_category": trophy.category if trophy else None,
            "trophy_subject": trophy.subject if trophy else None,
            "trophy_period_type": trophy.period_type if trophy else None,
            "trophy_language_code": trophy.language_code if trophy else None,
            "trophy_period_start": trophy.period_start.isoformat() if trophy and trophy.period_start else None,
            "flashcard_export_id": n.flashcard_export_id,
            "due_words_count": due[CardKind.WORDS] if cards_due else None,
            "due_sentences_count": due[CardKind.SENTENCES] if cards_due else None,
        })
    return out


def view(session: Session, user: User, rows: list) -> tuple[list, dict]:
    """Hide turned-off types and cards-due below the threshold; add the live cards-due count.

    Cards-due rows are created by cron, not here.
    """
    from app.services.notification_service.cards_due import (
        dismiss_stale_cards_due_notifications,
        sync_user_due_cards_state,
    )
    from app.services.notification_service.preference import filter_notifications_by_prefs
    from app.services.platform_config import get_cards_due_notify_threshold

    # Marks stale cards-due rows read; the rows passed in are the same session objects.
    count = user.last_known_due_cards_count
    if count is None:
        count = sync_user_due_cards_state(session, user)
    else:
        dismiss_stale_cards_due_notifications(session, user.id, count)
    session.commit()
    if count < get_cards_due_notify_threshold():
        rows = [n for n in rows if n.type != UserNotificationType.CARDS_DUE]
    return filter_notifications_by_prefs(user, rows), {"cards_due_count": count}


inbox = Inbox(
    UserNotification, User, describe=describe, tokens=device_tokens, badge=_get_unread_notification_badge_count
)
