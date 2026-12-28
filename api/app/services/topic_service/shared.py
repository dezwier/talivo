"""Shared helpers for split topics endpoints."""

# pylint: disable=no-member,not-callable

from dataclasses import dataclass
from typing import Optional

from sqlalchemy import and_, func, or_
from sqlmodel import Session, select

from app.core.exceptions import AuthorizationError, NotFoundError
from app.models.enums import TopicShareStatus, TopicWordType
from app.models.models import ConceptTopic, Topic, User
from app.models.user_notification import UserNotification
from app.models.user_topic import UserTopic
from app.schemas.topic import TopicResponse
from app.services.pack_access import has_all_packs, is_premium_pack
from app.services.subscription_service import get_subscriber_user_ids, is_user_subscriber
from app.services.user_service.public_dto import public_user_response


def require_topic(session: Session, topic_id: int) -> Topic:
    """Fetch topic or raise a canonical 404."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise NotFoundError("Topic not found")
    return topic


def require_first_topic_owner(session: Session, topic_id: int, user_id: int, detail: str) -> None:
    """Ensure the caller is first owner for topic-scoped admin actions."""
    if not user_is_first_owner(session, topic_id, user_id):
        raise AuthorizationError(detail)


def owner_membership_effective_clause():
    """Owner membership counts only for direct owners or accepted shares."""
    return (UserTopic.share_requested_by_user_id.is_(None)) | (
        UserTopic.share_status == TopicShareStatus.ACCEPTED.value
    )


def get_first_owner_id_for_topic(session: Session, topic_id: int) -> Optional[int]:
    """Return the first owner user_id for a topic (min user_id among owners), or None."""
    row = session.exec(
        select(func.min(UserTopic.user_id)).where(
            UserTopic.topic_id == topic_id,
            UserTopic.owner == True,  # noqa: E712
            owner_membership_effective_clause(),
        )
    ).first()
    return row


def user_is_first_owner(session: Session, topic_id: int, user_id: int) -> bool:
    """True iff user_id is the first owner (min user_id among owners for topic)."""
    first = get_first_owner_id_for_topic(session, topic_id)
    return first is not None and first == user_id


def user_owns_topic(session: Session, topic_id: int, user_id: int) -> bool:
    """True iff user is first owner or accepted co-owner for topic."""
    if user_is_first_owner(session, topic_id, user_id):
        return True
    return (
        session.exec(
            select(1).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == user_id,
                UserTopic.owner == True,  # noqa: E712
                UserTopic.shared == True,  # noqa: E712
                UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
            )
        ).first()
        is not None
    )


def user_has_accepted_shared_access(session: Session, topic_id: int, user_id: int) -> bool:
    """True iff user has an accepted share for the topic."""
    return (
        session.exec(
            select(1).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == user_id,
                UserTopic.shared == True,  # noqa: E712
                UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
            )
        ).first()
        is not None
    )


def user_can_view_topic(session: Session, topic: Topic, current_user: Optional[User]) -> bool:
    """True iff the topic is public or accessible to the current user."""
    from app.models.enums import TopicVisibility

    if topic.visibility == TopicVisibility.PUBLIC:
        return True
    if current_user is None:
        return False
    return user_is_first_owner(session, topic.id, current_user.id) or user_has_accepted_shared_access(
        session, topic.id, current_user.id
    )


def is_accepted_share(user_topic: UserTopic) -> bool:
    return bool(user_topic.shared and user_topic.share_status == TopicShareStatus.ACCEPTED.value)


@dataclass
class TopicListPrecomputed:
    """Precomputed data for building topic list responses without N+1 queries."""

    counts_map: dict
    shared_with_count_map: dict
    user_state_map: dict
    topic_to_creator_id: dict
    creators_map: dict
    is_first_owner_map: dict
    # The current user has every vocab pack (premium or admin).
    has_all_packs: bool = False


def precompute_topic_list_data(
    session: Session,
    topic_ids: list[int],
    current_user: Optional[User],
) -> TopicListPrecomputed:
    """Bulk-load counts, current user state, first-owner per topic, and creator user data."""
    if not topic_ids:
        return TopicListPrecomputed(
            counts_map={},
            shared_with_count_map={},
            user_state_map={},
            topic_to_creator_id={},
            creators_map={},
            is_first_owner_map={},
            has_all_packs=has_all_packs(session, current_user),
        )

    liked_counts = (
        session.exec(
            select(UserTopic.topic_id, func.count().label("cnt"))
            .where(UserTopic.topic_id.in_(topic_ids), UserTopic.liked == True)  # noqa: E712
            .group_by(UserTopic.topic_id)
        )
    ).all()
    sub_counts = (
        session.exec(
            select(UserTopic.topic_id, func.count().label("cnt"))
            .where(UserTopic.topic_id.in_(topic_ids), UserTopic.subscribed == True)  # noqa: E712
            .group_by(UserTopic.topic_id)
        )
    ).all()
    counts_by_id = {tid: (0, 0) for tid in topic_ids}
    for tid, cnt in liked_counts:
        prev = counts_by_id.get(tid, (0, 0))
        counts_by_id[tid] = (cnt, prev[1])
    for tid, cnt in sub_counts:
        prev = counts_by_id.get(tid, (0, 0))
        counts_by_id[tid] = (prev[0], cnt)

    share_recipient_countable = or_(
        and_(
            UserTopic.shared == True,  # noqa: E712
            UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
        ),
        UserTopic.share_status == TopicShareStatus.PENDING.value,
    )
    shared_with_rows = (
        session.exec(
            select(UserTopic.topic_id, func.count().label("cnt"))
            .where(UserTopic.topic_id.in_(topic_ids), share_recipient_countable)
            .group_by(UserTopic.topic_id)
        )
    ).all()
    shared_with_count_map = {tid: 0 for tid in topic_ids}
    for tid, cnt in shared_with_rows:
        shared_with_count_map[tid] = int(cnt or 0)

    user_state_map = {}
    if current_user:
        user_topic_rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == current_user.id,
                UserTopic.topic_id.in_(topic_ids),
            )
        ).all()
        for ut in user_topic_rows:
            user_state_map[ut.topic_id] = (
                ut.liked,
                ut.subscribed,
                is_accepted_share(ut),
                ut.owner,
                ut.share_status,
            )
        for tid in topic_ids:
            if tid not in user_state_map:
                user_state_map[tid] = (False, False, False, False, TopicShareStatus.NONE.value)

    owner_rows = session.exec(
        select(UserTopic.topic_id, func.min(UserTopic.user_id).label("first_owner_id"))
        .where(
            UserTopic.topic_id.in_(topic_ids),
            UserTopic.owner == True,  # noqa: E712
            owner_membership_effective_clause(),
        )
        .group_by(UserTopic.topic_id)
    ).all()
    topic_to_creator_id = {tid: uid for tid, uid in owner_rows}

    is_first_owner_map: dict = {}
    if current_user:
        owner_topic_ids_for_user = set(
            session.exec(
                select(UserTopic.topic_id).where(
                    UserTopic.user_id == current_user.id,
                    UserTopic.topic_id.in_(topic_ids),
                    UserTopic.owner == True,  # noqa: E712
                    owner_membership_effective_clause(),
                )
            ).all()
        )
        for tid in topic_ids:
            first_owner = topic_to_creator_id.get(tid)
            is_first_owner_map[tid] = (
                first_owner is not None and first_owner == current_user.id and tid in owner_topic_ids_for_user
            )

    creator_ids = list(dict.fromkeys(topic_to_creator_id.values()))
    creators_map = {}
    if creator_ids:
        users = session.exec(select(User).where(User.id.in_(creator_ids))).all()
        subscriber_ids = get_subscriber_user_ids(session, creator_ids)
        for user in users:
            creators_map[user.id] = public_user_response(
                user, is_subscriber=user.id in subscriber_ids
            )

    return TopicListPrecomputed(
        counts_map=counts_by_id,
        shared_with_count_map=shared_with_count_map,
        user_state_map=user_state_map,
        topic_to_creator_id=topic_to_creator_id,
        creators_map=creators_map,
        is_first_owner_map=is_first_owner_map,
        has_all_packs=has_all_packs(session, current_user),
    )


def build_topic_response(
    topic: Topic,
    session: Session,
    current_user: Optional[User] = None,
    precomputed: Optional[TopicListPrecomputed] = None,
) -> TopicResponse:
    """Build TopicResponse with computed liked_count, subscribed_count and user status."""
    if precomputed is not None:
        liked_count, subscribed_count = precomputed.counts_map.get(topic.id, (0, 0))
        shared_with_users_count = precomputed.shared_with_count_map.get(topic.id, 0)
        user_state = precomputed.user_state_map.get(topic.id)
        user_liked = user_state[0] if user_state else None
        user_subscribed = user_state[1] if user_state else None
        user_shared = user_state[2] if user_state else None
        user_topic_owner = user_state[3] if user_state else None
        user_share_status = user_state[4] if user_state else None
        user_is_first_topic_owner = precomputed.is_first_owner_map.get(topic.id)
        created_by_user_id = precomputed.topic_to_creator_id.get(topic.id)
        creator_resp = precomputed.creators_map.get(created_by_user_id) if created_by_user_id else None
        created_by_username = creator_resp.username if creator_resp else None
        created_by_user = creator_resp
    else:
        shared_with_users_count_raw = session.exec(
            select(func.count()).where(
                UserTopic.topic_id == topic.id,
                or_(
                    and_(
                        UserTopic.shared == True,  # noqa: E712
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                    UserTopic.share_status == TopicShareStatus.PENDING.value,
                ),
            )
        ).first()
        shared_with_users_count = int(shared_with_users_count_raw) if shared_with_users_count_raw is not None else 0

        liked_count = session.exec(
            select(func.count()).where(UserTopic.topic_id == topic.id, UserTopic.liked == True)  # noqa: E712
        ).one()
        subscribed_count = session.exec(
            select(func.count()).where(UserTopic.topic_id == topic.id, UserTopic.subscribed == True)  # noqa: E712
        ).one()

        user_liked = None
        user_subscribed = None
        user_shared = None
        user_topic_owner = None
        user_share_status = None
        user_is_first_topic_owner = None
        if current_user:
            user_topic = session.exec(
                select(UserTopic).where(
                    UserTopic.user_id == current_user.id,
                    UserTopic.topic_id == topic.id,
                )
            ).first()
            if user_topic:
                user_liked = user_topic.liked
                user_subscribed = user_topic.subscribed
                user_shared = is_accepted_share(user_topic)
                user_topic_owner = user_topic.owner
                user_share_status = user_topic.share_status
                user_is_first_topic_owner = user_is_first_owner(session, topic.id, current_user.id)
            else:
                user_liked = False
                user_subscribed = False
                user_shared = False
                user_topic_owner = False
                user_share_status = TopicShareStatus.NONE.value
                user_is_first_topic_owner = False

        created_by_user_id = get_first_owner_id_for_topic(session, topic.id)
        creator = session.get(User, created_by_user_id) if created_by_user_id else None
        created_by_username = creator.username if creator else None
        created_by_user = None
        if creator:
            created_by_user = public_user_response(
                creator, is_subscriber=is_user_subscriber(session, creator.id)
            )

    return TopicResponse(
        id=topic.id,
        name=topic.name,
        description=topic.description,
        icon=topic.icon,
        created_by_user_id=created_by_user_id if created_by_user_id is not None else 0,
        created_by_username=created_by_username,
        created_by_user=created_by_user,
        visibility=topic.visibility,
        word_type=topic.word_type or TopicWordType.SENTENCES,
        liked_count=liked_count,
        subscribed_count=subscribed_count,
        shared_with_users_count=shared_with_users_count,
        user_liked=user_liked,
        user_subscribed=user_subscribed,
        user_shared=user_shared,
        user_topic_owner=user_topic_owner,
        user_share_status=user_share_status,
        user_is_first_topic_owner=user_is_first_topic_owner,
        locked=is_premium_pack(topic)
        and not (
            precomputed.has_all_packs if precomputed is not None else has_all_packs(session, current_user)
        ),
        created_at=topic.created_at,
    )


def of_word_type(word_type: TopicWordType):
    """SQL condition: decks of this kind. A deck without one is a sentences deck."""
    return func.coalesce(Topic.word_type, TopicWordType.SENTENCES.value) == word_type.value


def delete_topic_rows(session: Session, topic: Topic) -> None:
    """Delete a topic and every row that points at it: its card links, its followers and the
    notifications about it (a share request, an answer). The cards themselves stay. Caller commits."""
    for model in (ConceptTopic, UserTopic, UserNotification):
        for row in session.exec(select(model).where(model.topic_id == topic.id)).all():
            session.delete(row)
    session.flush()
    session.delete(topic)
