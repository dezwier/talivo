"""Visibility filters reused by dictionary/query services."""
from typing import Optional

from sqlalchemy import and_
from sqlmodel import or_, select

from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Concept, ConceptTopic, Lemma, Topic, UserLemmaScript, UserTopic
from app.services.pack_view import pack_language, pack_links


def apply_user_id_filter(
    query, user_id: Optional[int], only_own_concepts: bool = False, learning_language: Optional[str] = None
):
    """The concepts in the user's dictionary (or only their own); none when logged out."""
    if user_id is None:
        return query.where(False)
    if only_own_concepts:
        return query.where(Concept.user_id == user_id)
    return query.where(concept_dictionary_visible_for_user(user_id, learning_language))


def started_concept_ids(user_id, language: str):
    """The cards ``user_id`` (an id or a column) is learning in ``language``."""
    return (
        select(Lemma.concept_id)
        .join(UserLemmaScript, UserLemmaScript.lemma_id == Lemma.id)
        .where(
            UserLemmaScript.user_id == user_id,
            Lemma.language_code == language,
            or_(UserLemmaScript.leitner_bin > 0, UserLemmaScript.last_review_time.is_not(None)),
        )
    )


def started_outside_followed_packs(user_id, language: str, links):
    """The cards ``user_id`` is learning in ``language`` that no deck they follow holds as the
    language orders them (``links``: ``pack_links(language)``). Only these fall back on the pack
    they have in the shared order; a card in a followed pack of the language is that pack's alone,
    so it lists and counts once."""
    followed = (
        select(links.c.concept_id)
        .select_from(links)
        .join(
            UserTopic,
            and_(
                UserTopic.topic_id == links.c.topic_id,
                UserTopic.user_id == user_id,
                UserTopic.subscribed == True,  # type: ignore  # noqa: E712
            ),
        )
    )
    return started_concept_ids(user_id, language).where(Lemma.concept_id.not_in(followed))


def concept_dictionary_visible_for_user(user_id_column, learning_language: Optional[str] = None):
    """SQL condition: the concept is in this user's dictionary. Their own (unless it is on a public
    topic: then that topic decides, so unfollowing a word deck takes its cards away even from the
    person who wrote them), any concept of a public topic they subscribe to (community decks), or of
    a topic they may edit (owner, or an accepted share).
    ``user_id_column`` is a user id or a column holding one.

    ``learning_language``: the vocab packs they follow hold the cards of that language's own
    order (services/pack_view.py). A card they already learn in it also stays theirs through
    the pack it has in the shared order, so a card that moved to a pack they do not follow keeps
    its reviews. Without it (the due-cards count over all users) the shared order decides."""
    learning_language = pack_language(learning_language)
    links = pack_links(learning_language)
    on_public_topic = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .where(Topic.visibility == TopicVisibility.PUBLIC)
    )
    subscribed_topics_subquery = (
        select(links.c.concept_id)
        .select_from(links)
        .join(Topic, links.c.topic_id == Topic.id)
        .join(
            UserTopic,
            and_(
                UserTopic.topic_id == Topic.id,
                UserTopic.user_id == user_id_column,
                UserTopic.subscribed == True,  # type: ignore  # noqa: E712
            ),
        )
        .where(Topic.visibility == TopicVisibility.PUBLIC)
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
                        UserTopic.shared == True,  # type: ignore  # noqa: E712
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                ),
            ),
        )
        .distinct()
        .subquery()
    )
    conditions = [
        and_(Concept.user_id == user_id_column, Concept.id.not_in(on_public_topic)),
        Concept.id.in_(select(subscribed_topics_subquery.c.concept_id)),
        Concept.id.in_(select(editable_topics_subquery.c.concept_id)),
    ]
    if learning_language is not None:
        followed_before = (
            select(ConceptTopic.concept_id)
            .join(Topic, ConceptTopic.topic_id == Topic.id)
            .join(
                UserTopic,
                and_(
                    UserTopic.topic_id == Topic.id,
                    UserTopic.user_id == user_id_column,
                    UserTopic.subscribed == True,  # type: ignore  # noqa: E712
                ),
            )
            .where(Topic.visibility == TopicVisibility.PUBLIC)
        )
        conditions.append(
            and_(
                Concept.id.in_(followed_before),
                Concept.id.in_(started_concept_ids(user_id_column, learning_language)),
            )
        )
    return or_(*conditions)
