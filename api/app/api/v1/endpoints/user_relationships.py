"""
User relationship endpoints (friend requests + block).
"""
from fastapi import APIRouter, Depends, Query
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.leaderboard import LeaderboardResponse
from app.schemas.user_relationship import (
    UserRelationshipActionRequest,
    UserRelationshipResponse,
)
from app.services import user_relationship_service as relationships

router = APIRouter(prefix="/user-relationships", tags=["user-relationships"])


@router.get("/{target_user_id}", response_model=UserRelationshipResponse)
async def get_user_relationship(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    relationships.require_target_user(session, current_user.id, target_user_id)
    return relationships.relationship_response(
        target_user_id,
        relationships.get_relationship_row(session, current_user.id, target_user_id),
    )


@router.post("/friend-request", response_model=UserRelationshipResponse)
async def send_friend_request(
    body: UserRelationshipActionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.send_friend_request(session, current_user.id, body.target_user_id)


@router.post("/friend-request/{target_user_id}/accept", response_model=UserRelationshipResponse)
async def accept_friend_request(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.accept_friend_request(session, current_user.id, target_user_id)


@router.post("/friend-request/{target_user_id}/reject", response_model=UserRelationshipResponse)
async def reject_friend_request(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.reject_friend_request(session, current_user.id, target_user_id)


@router.post("/friend-request/{target_user_id}/cancel", response_model=UserRelationshipResponse)
async def cancel_friend_request(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.cancel_friend_request(session, current_user.id, target_user_id)


@router.post("/friend/{target_user_id}/remove", response_model=UserRelationshipResponse)
async def remove_friend(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.remove_friend(session, current_user.id, target_user_id)


@router.post("/block", response_model=UserRelationshipResponse)
async def block_user(
    body: UserRelationshipActionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.block_user(session, current_user.id, body.target_user_id)


@router.post("/unblock", response_model=UserRelationshipResponse)
async def unblock_user(
    body: UserRelationshipActionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.unblock_user(session, current_user.id, body.target_user_id)


@router.get("/friends/me", response_model=list[int])
async def get_my_friend_ids(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.list_friend_ids(session, current_user.id)


@router.get("/friends/me/list", response_model=LeaderboardResponse)
async def get_my_friends_list(
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: int = Query(0, ge=0, description="Skip this many items"),
    limit: int = Query(5, ge=1, le=100, description="Max items to return"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return relationships.build_friends_leaderboard(
        session,
        current_user.id,
        page=page,
        limit=limit,
        offset=offset,
    )
