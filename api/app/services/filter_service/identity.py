"""Whose visibility a dictionary query runs as: never the client's word alone."""
from __future__ import annotations

from typing import Optional

from sqlmodel import Session, select

from app.models.enums import TopicVisibility
from app.models.models import Topic, User
from app.models.user_topic import UserTopic
from app.schemas.filter import FilterConfig
from app.services.concept_service.acl import PREVIEW_SHARE_STATUSES


def _parse_topic_ids(raw: Optional[str]) -> list[int]:
    return [int(part) for part in (raw or "").split(",") if part.strip().isdigit()]


def _can_preview_topics(session: Session, topic_ids: list[int], viewer: Optional[User]) -> bool:
    """True when every topic is public, or shared with the viewer (pending or accepted)."""
    if not topic_ids:
        return False
    topics = session.exec(select(Topic).where(Topic.id.in_(topic_ids))).all()
    if len(topics) != len(set(topic_ids)):
        return False
    private_ids = [t.id for t in topics if t.visibility != TopicVisibility.PUBLIC]
    if not private_ids:
        return True
    if viewer is None:
        return False
    shared_ids = set(
        session.exec(
            select(UserTopic.topic_id).where(
                UserTopic.user_id == viewer.id,
                UserTopic.topic_id.in_(private_ids),
                UserTopic.shared == True,  # noqa: E712
                UserTopic.share_status.in_(PREVIEW_SHARE_STATUSES),
            )
        ).all()
    )
    return set(private_ids) <= shared_ids


def effective_user_id(
    session: Session, requested: Optional[int], topic_ids: Optional[str], viewer: Optional[User]
) -> Optional[int]:
    """``requested`` when it is the viewer, or a topic creator whose topics the viewer may preview
    (the app sends the creator's id to show a public or pending-shared topic as its creator sees it);
    otherwise the viewer's own id (None when logged out)."""
    own = viewer.id if viewer is not None else None
    if requested is None or requested == own:
        return requested
    if _can_preview_topics(session, _parse_topic_ids(topic_ids), viewer):
        return requested
    return own


def resolve_filter_identity(session: Session, config: FilterConfig, viewer: Optional[User]) -> FilterConfig:
    """``config`` with a ``user_id`` the viewer may use. As another user (a topic preview, also
    for a logged-out viewer), only the requested topics' cards: that user's progress filters, cards
    without a topic and cards outside the "available" decks are dropped."""
    user_id = effective_user_id(session, config.user_id, config.topic_ids, viewer)
    if viewer is not None:  # the packs as the viewer's learning language orders them
        config = config.model_copy(update={"learning_language": viewer.lang_learning})
    own = viewer.id if viewer is not None else None
    if user_id is None or user_id == own:
        return config.model_copy(update={"user_id": user_id})
    return config.model_copy(
        update={
            "user_id": user_id,
            "include_without_topic": False,
            "available_topic_ids": None,
            "leitner_bins": None,
            "learning_status": None,
            "only_own_concepts": None,
        }
    )


def public_stats_filter(config: FilterConfig, user_id: int) -> FilterConfig:
    """The filter for another user's public statistics: their id and the caller's languages and card
    kinds only. Search, topics and the rest are the caller's words about someone else's cards, so they are
    dropped (counts by search text would tell what a private card says); a kind tells nothing of that."""
    return FilterConfig(user_id=user_id, visible_languages=config.visible_languages, card_kinds=config.card_kinds)
