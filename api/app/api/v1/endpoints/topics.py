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
from app.schemas.topic import (
    TopicResponse,
    CreateTopicRequest,
    UpdateTopicRequest,
    TopicsResponse
)

router = APIRouter(prefix="/topics", tags=["topics"])


@router.get("", response_model=TopicsResponse)
async def get_topics(
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """Get topics, optionally filtered by user. Sorted by created_at descending (most recent first).
    When user is not authenticated (logged out), returns only public topics.
    When user is authenticated, returns topics created by that user plus public topics."""
    from app.models.enums import TopicVisibility
    from sqlalchemy import or_
    
    user_id = current_user.id if current_user else None
    if user_id is None:
        # When logged out, return only public topics
        query = select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)
    else:
        # When logged in, return topics created by user OR public topics
        query = select(Topic).where(
            or_(
                Topic.created_by_user_id == user_id,
                Topic.visibility == TopicVisibility.PUBLIC
            )
        )
    query = query.order_by(Topic.created_at.desc())  # type: ignore
    topics = session.exec(query).all()
    return TopicsResponse(
        topics=[TopicResponse.model_validate(topic) for topic in topics]
    )


@router.post("", response_model=TopicResponse, status_code=status.HTTP_201_CREATED)
async def create_topic(
    request: CreateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Create a new topic or return existing one if it already exists for this user."""
    from app.models.enums import TopicVisibility
    
    topic_name_lower = request.name.lower().strip()
    
    # Check if topic already exists for this user
    existing_topic = session.exec(
        select(Topic).where(
            Topic.name.ilike(topic_name_lower),  # type: ignore[attr-defined]
            Topic.created_by_user_id == current_user.id
        )
    ).first()
    
    if existing_topic:
        return TopicResponse.model_validate(existing_topic)
    
    # Create new topic
    topic = Topic(
        name=topic_name_lower,
        description=request.description,
        icon=request.icon,
        created_by_user_id=current_user.id,
        visibility=request.visibility or TopicVisibility.PRIVATE
    )
    session.add(topic)
    session.commit()
    session.refresh(topic)
    
    return TopicResponse.model_validate(topic)


@router.get("/{topic_id}", response_model=TopicResponse)
async def get_topic(
    topic_id: int,
    session: Session = Depends(get_session)
):
    """Get a topic by ID."""
    topic = session.get(Topic, topic_id)
    if not topic:
        from fastapi import HTTPException
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    
    return TopicResponse.model_validate(topic)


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
        from fastapi import HTTPException
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    
    # Verify user owns the topic
    if topic.created_by_user_id != current_user.id:
        from fastapi import HTTPException
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot update another user's topic"
        )
    
    # Update fields if provided
    if request.name is not None:
        topic.name = request.name.lower().strip()
    if request.description is not None:
        topic.description = request.description if request.description.strip() else None
    if request.icon is not None:
        topic.icon = request.icon.strip() if request.icon.strip() else None
    if request.visibility is not None:
        topic.visibility = request.visibility
    
    session.add(topic)
    session.commit()
    session.refresh(topic)
    
    return TopicResponse.model_validate(topic)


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

