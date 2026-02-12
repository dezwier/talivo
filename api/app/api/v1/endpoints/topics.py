"""
Topics endpoint.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, status, HTTPException
from sqlmodel import Session, select
from typing import Optional
from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import Topic, User
from app.models.concept_topic import ConceptTopic
from app.models.user_topic import UserTopic
from app.models.user_notification import UserNotification, UserNotificationType
from app.schemas.topic import (
    TopicResponse,
    CreateTopicRequest,
    UpdateTopicRequest,
    TopicsResponse,
    ShareTopicRequest,
    SharedWithResponse,
    SharedWithUserResponse,
)

router = APIRouter(prefix="/topics", tags=["topics"])


def build_topic_response(topic: Topic, session: Session, current_user: Optional[User] = None) -> TopicResponse:
    """Build TopicResponse with computed liked_count, subscribed_count and user status."""
    # Count total likes
    liked_user_topics = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic.id,
            UserTopic.liked == True  # type: ignore
        )
    ).all()
    liked_count = len(liked_user_topics)
    
    # Count total subscribers
    subscribed_user_topics = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic.id,
            UserTopic.subscribed == True  # type: ignore
        )
    ).all()
    subscribed_count = len(subscribed_user_topics)
    
    # Count users this topic is shared with (for private topics)
    shared_user_topics = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic.id,
            UserTopic.shared == True  # type: ignore
        )
    ).all()
    shared_count = len(shared_user_topics)
    
    # Get user's status if authenticated
    user_liked = None
    user_subscribed = None
    user_shared = None
    
    if current_user:
        user_topic = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == current_user.id,
                UserTopic.topic_id == topic.id
            )
        ).first()
        
        if user_topic:
            user_liked = user_topic.liked
            user_subscribed = user_topic.subscribed
            user_shared = user_topic.shared
        else:
            # Explicitly set to False when no UserTopic record exists
            user_liked = False
            user_subscribed = False
            user_shared = False

    # Load creator for avatar/display
    creator = session.get(User, topic.created_by_user_id)
    created_by_username = creator.username if creator else None
    created_by_image_url = getattr(creator, "image_url", None) if creator else None

    return TopicResponse(
        id=topic.id,
        name=topic.name,
        description=topic.description,
        icon=topic.icon,
        created_by_user_id=topic.created_by_user_id,
        created_by_username=created_by_username,
        created_by_image_url=created_by_image_url,
        visibility=topic.visibility,
        liked_count=liked_count,
        subscribed_count=subscribed_count,
        shared_count=shared_count,
        user_liked=user_liked,
        user_subscribed=user_subscribed,
        user_shared=user_shared,
        created_at=topic.created_at
    )


@router.get("", response_model=TopicsResponse)
async def get_topics(
    only_own: bool = False,
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """Get topics, optionally filtered by user. Sorted by created_at descending (most recent first).
    
    Args:
        only_own: If True, only return topics created by the current user (requires authentication)
        current_user: The authenticated user (optional)
    
    When only_own=True and user is authenticated:
    - Returns only topics created by that user
    
    When only_own=False:
    - When user is not authenticated (logged out), returns only public topics
    - When user is authenticated, returns:
      - Topics created by that user
      - Public topics
      - Topics where user has subscribed=True (public topics)
      - Topics where user has shared=True (private topics)"""
    from app.models.enums import TopicVisibility
    from sqlalchemy import or_
    
    user_id = current_user.id if current_user else None
    
    # If only_own is True, require authentication and return only user's topics
    if only_own:
        if user_id is None:
            # Return empty list if not authenticated
            return TopicsResponse(topics=[])
        query = select(Topic).where(Topic.created_by_user_id == user_id)
    elif user_id is None:
        # When logged out, return only public topics
        query = select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)
    else:
        # Get topic IDs where user has subscribed or shared
        user_topics = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user_id,
                or_(
                    UserTopic.subscribed == True,  # type: ignore
                    UserTopic.shared == True  # type: ignore
                )
            )
        ).all()
        borrowed_topic_ids = [ut.topic_id for ut in user_topics]
        
        # When logged in, return:
        # 1. Topics created by user
        # 2. Public topics
        # 3. Topics where user has subscribed or shared (borrowed topics)
        conditions = [
            Topic.created_by_user_id == user_id,
            Topic.visibility == TopicVisibility.PUBLIC
        ]
        
        if borrowed_topic_ids:
            conditions.append(Topic.id.in_(borrowed_topic_ids))  # type: ignore[attr-defined]
        
        query = select(Topic).where(or_(*conditions))
    query = query.order_by(Topic.created_at.desc())  # type: ignore[attr-defined]
    topics = session.exec(query).all()
    return TopicsResponse(
        topics=[build_topic_response(topic, session, current_user) for topic in topics]
    )


@router.get("/shared-by-me", response_model=TopicsResponse)
async def get_shared_topics(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Get topics created by the current user that have been shared with other users."""
    from datetime import datetime
    
    # Find topics created by user that have UserTopic records with shared=True for other users
    shared_topics = session.exec(
        select(Topic)
        .join(UserTopic, Topic.id == UserTopic.topic_id)
        .where(
            Topic.created_by_user_id == current_user.id,
            UserTopic.shared == True,  # type: ignore
            UserTopic.user_id != current_user.id
        )
        .distinct()
    ).all()
    
    # Build responses with user status
    topic_responses = [
        build_topic_response(topic, session, current_user) 
        for topic in shared_topics
    ]
    
    # Sort by created_at descending (most recent first)
    topic_responses.sort(
        key=lambda t: t.created_at or datetime.min, 
        reverse=True
    )
    
    return TopicsResponse(topics=topic_responses)


@router.post("", response_model=TopicResponse, status_code=status.HTTP_201_CREATED)
async def create_topic(
    request: CreateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Create a new topic or return existing one if it already exists for this user."""
    from app.models.enums import TopicVisibility
    
    topic_name_stripped = request.name.strip()
    topic_name_lower = topic_name_stripped.lower()

    # Enforce unique (user_id, icon): no two topics for this user with the same non-empty icon
    icon_value = request.icon.strip() if request.icon else None
    if icon_value:
        existing_by_icon = session.exec(
            select(Topic).where(
                Topic.created_by_user_id == current_user.id,
                Topic.icon == icon_value,
            )
        ).first()
        if existing_by_icon:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="You already use this icon on another topic. Each topic must have a unique icon—please choose a different one.",
            )

    # Check if topic already exists for this user (case-insensitive)
    existing_topic = session.exec(
        select(Topic).where(
            Topic.name.ilike(topic_name_lower),  # type: ignore[attr-defined]
            Topic.created_by_user_id == current_user.id
        )
    ).first()

    if existing_topic:
        return build_topic_response(existing_topic, session, current_user)

    # Create new topic (preserve user's casing)
    topic = Topic(
        name=topic_name_stripped,
        description=request.description,
        icon=icon_value,
        created_by_user_id=current_user.id,
        visibility=request.visibility or TopicVisibility.PRIVATE
    )
    session.add(topic)
    session.commit()
    session.refresh(topic)
    
    return build_topic_response(topic, session, current_user)


@router.get("/{topic_id}", response_model=TopicResponse)
async def get_topic(
    topic_id: int,
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """Get a topic by ID."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    
    return build_topic_response(topic, session, current_user)


@router.put("/{topic_id}", response_model=TopicResponse)
async def update_topic(
    topic_id: int,
    request: UpdateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Update a topic by ID."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    
    # Verify user owns the topic
    if topic.created_by_user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot update another user's topic"
        )
    
    # Update fields if provided (preserve user's exact casing for name)
    name_stripped = request.name.strip() if request.name is not None else None
    if name_stripped is not None:
        topic.name = name_stripped
    if request.description is not None:
        topic.description = request.description if request.description.strip() else None
    if request.icon is not None:
        new_icon = request.icon.strip() if request.icon.strip() else None
        if new_icon:
            # Enforce unique (user_id, icon): no other topic of this user may use this icon
            other_with_icon = session.exec(
                select(Topic).where(
                    Topic.created_by_user_id == current_user.id,
                    Topic.icon == new_icon,
                    Topic.id != topic_id,
                )
            ).first()
            if other_with_icon:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="You already use this icon on another topic. Each topic must have a unique icon—please choose a different one.",
                )
        topic.icon = new_icon
    if request.visibility is not None:
        from app.models.enums import TopicVisibility
        new_visibility = request.visibility
        topic.visibility = new_visibility
        # When switching to public: clear all shared (set shared=False).
        # When switching to private: clear all followers (set subscribed=False).
        user_topics = session.exec(
            select(UserTopic).where(UserTopic.topic_id == topic.id)
        ).all()
        for ut in user_topics:
            if new_visibility == TopicVisibility.PUBLIC and ut.shared:
                ut.shared = False
            if new_visibility == TopicVisibility.PRIVATE and ut.subscribed:
                ut.subscribed = False
    
    session.add(topic)
    session.commit()
    session.refresh(topic)
    # Ensure response uses the exact name we accepted (in case of DB/trigger normalization)
    if name_stripped is not None:
        topic.name = name_stripped
    
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/like", response_model=TopicResponse)
async def toggle_like_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Toggle like status for a topic."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Get or create UserTopic record
    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.user_id == current_user.id,
            UserTopic.topic_id == topic_id
        )
    ).first()
    
    if user_topic:
        # Toggle liked status
        user_topic.liked = not user_topic.liked
        session.add(user_topic)
    else:
        # Create new UserTopic with liked=True
        user_topic = UserTopic(
            user_id=current_user.id,
            topic_id=topic_id,
            liked=True,
            subscribed=False,
            shared=False
        )
        session.add(user_topic)
    
    session.commit()
    session.refresh(topic)
    
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/subscribe", response_model=TopicResponse)
async def toggle_subscribe_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Toggle subscribe status for a topic."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Prevent users from following their own topics
    if topic.created_by_user_id == current_user.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You cannot follow your own topics"
        )
    
    # Prevent users from following private topics
    if topic.visibility == 'private':
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You cannot follow private topics"
        )
    
    # Get or create UserTopic record
    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.user_id == current_user.id,
            UserTopic.topic_id == topic_id
        )
    ).first()
    
    newly_subscribed = False
    if user_topic:
        # Toggle subscribed status
        user_topic.subscribed = not user_topic.subscribed
        newly_subscribed = user_topic.subscribed
        session.add(user_topic)
    else:
        # Create new UserTopic with subscribed=True
        user_topic = UserTopic(
            user_id=current_user.id,
            topic_id=topic_id,
            liked=False,
            subscribed=True,
            shared=False
        )
        session.add(user_topic)
        newly_subscribed = True

    if newly_subscribed:
        # Notify topic owner that someone followed their public topic
        session.add(
            UserNotification(
                user_id=topic.created_by_user_id,
                type=UserNotificationType.TOPIC_FOLLOWED,
                topic_id=topic_id,
                actor_user_id=current_user.id,
            )
        )
    
    session.commit()
    session.refresh(topic)
    
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/share", response_model=TopicResponse)
async def share_topic(
    topic_id: int,
    request: ShareTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Share a private topic with a specific user (one-way action).
    
    Only the topic owner can share a topic.
    Only private topics can be shared.
    """
    from app.models.enums import TopicVisibility
    
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Verify user owns the topic
    if topic.created_by_user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the topic owner can share a topic"
        )
    
    # Verify topic is private
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only private topics can be shared"
        )
    
    # Verify target user exists
    target_user = session.get(User, request.target_user_id)
    if not target_user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Target user not found"
        )
    
    # Prevent sharing with yourself
    if request.target_user_id == current_user.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot share topic with yourself"
        )
    
    # Get or create UserTopic record for target user
    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.user_id == request.target_user_id,
            UserTopic.topic_id == topic_id
        )
    ).first()
    
    if user_topic:
        # Set shared to True (one-way, doesn't toggle)
        user_topic.shared = True
        session.add(user_topic)
    else:
        # Create new UserTopic with shared=True
        user_topic = UserTopic(
            user_id=request.target_user_id,
            topic_id=topic_id,
            liked=False,
            subscribed=False,
            shared=True
        )
        session.add(user_topic)
    
    # Notify target user that a topic was shared with them
    session.add(
        UserNotification(
            user_id=request.target_user_id,
            type=UserNotificationType.TOPIC_SHARED,
            topic_id=topic_id,
            actor_user_id=current_user.id,
        )
    )
    
    session.commit()
    session.refresh(topic)
    
    return build_topic_response(topic, session, current_user)


@router.get("/{topic_id}/shared-with", response_model=SharedWithResponse)
async def get_topic_shared_with(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """List users this topic is shared with. Only the topic owner may call."""
    from app.models.enums import TopicVisibility

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found",
        )
    if topic.created_by_user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the topic owner can list shared-with users",
        )
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only private topics have a shared-with list",
        )

    shared_user_topics = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic_id,
            UserTopic.shared == True,  # type: ignore
        )
    ).all()
    user_ids = [ut.user_id for ut in shared_user_topics]
    if not user_ids:
        return SharedWithResponse(users=[])

    users = session.exec(select(User).where(User.id.in_(user_ids))).all()
    return SharedWithResponse(
        users=[
            SharedWithUserResponse(
                id=u.id,
                username=u.username,
                full_name=getattr(u, "full_name", None),
                image_url=getattr(u, "image_url", None),
            )
            for u in users
        ]
    )


@router.delete("/{topic_id}/share/{user_id}", response_model=TopicResponse)
async def unshare_topic(
    topic_id: int,
    user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Unshare a topic with a user (set shared=False). Only the topic owner may call. Returns updated topic."""
    from app.models.enums import TopicVisibility

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found",
        )
    if topic.created_by_user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the topic owner can unshare",
        )
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only private topics can be unshared",
        )

    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic_id,
            UserTopic.user_id == user_id,
        )
    ).first()
    if not user_topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic is not shared with this user",
        )
    user_topic.shared = False
    session.add(user_topic)
    session.commit()
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


@router.delete("/{topic_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Delete a topic by ID. Only the topic creator can delete it.
    
    IMPORTANT: This operation preserves all underlying data:
    - Concepts are NOT deleted (they remain in the database)
    - Lemmas are NOT deleted (they remain in the database)
    - UserLemmas (cards) are NOT deleted (user progress is preserved)
    
    Only the topic itself and its associations (ConceptTopic, UserTopic) are removed.
    """
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Verify user owns the topic
    if topic.created_by_user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot delete another user's topic"
        )
    
    # Delete all ConceptTopic records that reference this topic
    # This removes the association between concepts and this topic, but does NOT delete the concepts themselves
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
    ).all()
    for concept_topic in concept_topics:
        session.delete(concept_topic)
    
    # Delete all UserTopic records that reference this topic
    # This removes user subscriptions to this topic, but does NOT delete user data
    user_topics = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id)
    ).all()
    for user_topic in user_topics:
        session.delete(user_topic)
    
    # Delete the topic itself
    # Note: Concepts, Lemmas, and UserLemmas (cards) remain intact
    session.delete(topic)
    session.commit()
    
    return None

