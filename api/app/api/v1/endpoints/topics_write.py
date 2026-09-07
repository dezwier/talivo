"""Topics write endpoints."""

from fastapi import APIRouter, Depends, Query, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.topic import CreateTopicRequest, TopicResponse, UpdateTopicRequest
from app.services.topic_service import write

router = APIRouter(prefix="/topics", tags=["topics"])


@router.post("", response_model=TopicResponse, status_code=status.HTTP_201_CREATED)
async def create_topic(
    request: CreateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Create a new topic or return existing one if it already exists for this user."""
    return write.create_topic(session, current_user, request)


@router.put("/{topic_id}", response_model=TopicResponse)
async def update_topic(
    topic_id: int,
    request: UpdateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Update a topic by ID."""
    return write.update_topic(session, current_user, topic_id, request)


@router.delete("/{topic_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_topic(
    topic_id: int,
    delete_cards: bool = Query(False),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Delete a topic by ID. Only the topic creator can delete it."""
    write.delete_topic(session, current_user, topic_id, delete_cards=delete_cards)
    return None
