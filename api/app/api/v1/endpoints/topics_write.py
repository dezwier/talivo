"""Topics write endpoints."""

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import and_
from sqlmodel import Session, select

from app.services.topic_service.shared import (
    build_topic_response,
    require_first_topic_owner,
    require_topic,
    user_owns_topic,
)
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility, TopicWordType
from app.models.models import Topic, User
from app.models.user_topic import UserTopic
from app.schemas.topic import CreateTopicRequest, TopicResponse, UpdateTopicRequest
from app.services.concept_service import (
    delete_concept_and_associated_resources_no_commit,
    user_can_edit_concept,
)
from app.services.subscription_service import is_user_subscriber
from app.services.topic_quota_service import get_owned_topic_count, get_topic_islands_limit

router = APIRouter(prefix="/topics", tags=["topics"])


@router.post("", response_model=TopicResponse, status_code=status.HTTP_201_CREATED)
async def create_topic(
    request: CreateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Create a new topic or return existing one if it already exists for this user."""
    topic_name_stripped = request.name.strip()
    topic_name_lower = topic_name_stripped.lower()

    icon_value = request.icon.strip() if request.icon else None
    if icon_value:
        existing_by_icon = session.exec(
            select(Topic)
            .join(
                UserTopic,
                and_(
                    Topic.id == UserTopic.topic_id,
                    UserTopic.user_id == current_user.id,
                    UserTopic.owner == True,  # noqa: E712
                ),
            )
            .where(Topic.icon == icon_value)
        ).first()
        if existing_by_icon:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="You already use this icon on another topic. Each topic must have a unique icon—please choose a different one.",
            )

    owned_topic_ids = select(UserTopic.topic_id).where(
        UserTopic.user_id == current_user.id,
        UserTopic.owner == True,  # noqa: E712
    )
    existing_topic = session.exec(
        select(Topic).where(Topic.name.ilike(topic_name_lower), Topic.id.in_(owned_topic_ids))
    ).first()
    if existing_topic:
        return build_topic_response(existing_topic, session, current_user)

    is_admin = getattr(current_user, "is_admin", False)
    if not is_admin and not is_user_subscriber(session, current_user.id):
        owned_count = get_owned_topic_count(session, current_user.id)
        limit = get_topic_islands_limit(False)
        if limit is not None and owned_count >= limit:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Maximum number of topic islands reached ({limit}). Get premium for unlimited.",
            )

    visibility = request.visibility or TopicVisibility.PRIVATE
    if not getattr(current_user, "is_admin", False) and visibility == TopicVisibility.PUBLIC:
        visibility = TopicVisibility.PRIVATE

    word_type = TopicWordType.SENTENCES

    topic = Topic(
        name=topic_name_stripped,
        description=request.description,
        icon=icon_value,
        visibility=visibility,
        word_type=word_type,
    )
    session.add(topic)
    session.commit()
    session.refresh(topic)
    session.add(
        UserTopic(
            user_id=current_user.id,
            topic_id=topic.id,
            owner=True,
            liked=False,
            subscribed=False,
            shared=False,
            share_status=TopicShareStatus.NONE.value,
        )
    )
    session.commit()
    return build_topic_response(topic, session, current_user)


@router.put("/{topic_id}", response_model=TopicResponse)
async def update_topic(
    topic_id: int,
    request: UpdateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update a topic by ID."""
    topic = require_topic(session, topic_id)
    if not user_owns_topic(session, topic_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot update another user's topic")

    name_stripped = request.name.strip() if request.name is not None else None
    if name_stripped is not None:
        topic.name = name_stripped
    if request.description is not None:
        topic.description = request.description if request.description.strip() else None
    if request.icon is not None:
        new_icon = request.icon.strip() if request.icon.strip() else None
        if new_icon:
            other_with_icon = session.exec(
                select(Topic)
                .join(
                    UserTopic,
                    and_(
                        Topic.id == UserTopic.topic_id,
                        UserTopic.user_id == current_user.id,
                        UserTopic.owner == True,  # noqa: E712
                    ),
                )
                .where(Topic.icon == new_icon, Topic.id != topic_id)
            ).first()
            if other_with_icon:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="You already use this icon on another topic. Each topic must have a unique icon—please choose a different one.",
                )
        topic.icon = new_icon

    if request.visibility is not None:
        new_visibility = request.visibility
        if new_visibility == TopicVisibility.PUBLIC and not getattr(current_user, "is_admin", False):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only admins can make topics public",
            )
        topic.visibility = new_visibility
        user_topics = session.exec(select(UserTopic).where(UserTopic.topic_id == topic.id)).all()
        for user_topic in user_topics:
            if new_visibility == TopicVisibility.PUBLIC and user_topic.shared:
                user_topic.shared = False
                user_topic.owner = False
                user_topic.share_status = TopicShareStatus.CANCELLED.value
            if new_visibility == TopicVisibility.PRIVATE and user_topic.subscribed:
                user_topic.subscribed = False

    session.add(topic)
    session.commit()
    session.refresh(topic)
    if name_stripped is not None:
        topic.name = name_stripped
    return build_topic_response(topic, session, current_user)


@router.delete("/{topic_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_topic(
    topic_id: int,
    delete_cards: bool = Query(False),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete a topic by ID. Only the topic creator can delete it."""
    topic = require_topic(session, topic_id)
    require_first_topic_owner(
        session,
        topic_id,
        current_user.id,
        detail="Cannot delete another user's topic",
    )

    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
    ).all()
    concept_ids = list({concept_topic.concept_id for concept_topic in concept_topics})

    if delete_cards:
        for concept_id in concept_ids:
            # Cards shared across topics must not be hard-deleted — that would
            # remove them from other decks and wipe other learners' SRS.
            other_topic_link = session.exec(
                select(ConceptTopic).where(
                    ConceptTopic.concept_id == concept_id,
                    ConceptTopic.topic_id != topic_id,
                )
            ).first()
            if other_topic_link is not None:
                continue
            if not user_can_edit_concept(session, concept_id, current_user.id):
                continue
            delete_concept_and_associated_resources_no_commit(session, concept_id)

    # Detach remaining concept links for this topic (multi-topic cards, cards
    # the caller cannot edit, or delete_cards=false).
    remaining_links = session.exec(
        select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
    ).all()
    for concept_topic in remaining_links:
        session.delete(concept_topic)
    user_topics = session.exec(select(UserTopic).where(UserTopic.topic_id == topic_id)).all()
    for user_topic in user_topics:
        session.delete(user_topic)
    session.delete(topic)
    session.commit()
    return None
