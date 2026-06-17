"""
User relationship endpoints (friend requests + block).
"""
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlmodel import Session, or_, select

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.user_user import UserUser
from app.schemas.auth import UserResponse
from app.schemas.leaderboard import LeaderboardEntry, LeaderboardResponse
from app.schemas.user_relationship import (
    UserRelationshipActionRequest,
    UserRelationshipResponse,
)
from app.services.subscription_service import get_subscriber_user_ids

router = APIRouter(prefix="/user-relationships", tags=["user-relationships"])


def _pair(a: int, b: int) -> tuple[int, int]:
    return (a, b) if a < b else (b, a)


def _get_row(session: Session, a: int, b: int) -> UserUser | None:
    p1, p2 = _pair(a, b)
    return session.exec(
        select(UserUser).where(UserUser.user_id1 == p1, UserUser.user_id2 == p2)
    ).first()


def _require_target(session: Session, current_user_id: int, target_user_id: int) -> User:
    if target_user_id == current_user_id:
        raise HTTPException(status_code=400, detail="Cannot perform this action on yourself")
    target = session.get(User, target_user_id)
    if target is None:
        raise HTTPException(status_code=404, detail="Target user not found")
    return target


def _to_response(target_user_id: int, row: UserUser | None) -> UserRelationshipResponse:
    if row is None:
        return UserRelationshipResponse(target_user_id=target_user_id, relationship_type="none")
    return UserRelationshipResponse(
        target_user_id=target_user_id,
        relationship_type=row.relationship_type,
        action_user_id=row.action_user_id,
        created_at=row.created_at,
        updated_at=row.updated_at,
    )


@router.get("/{target_user_id}", response_model=UserRelationshipResponse)
async def get_user_relationship(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    _require_target(session, current_user.id, target_user_id)
    return _to_response(target_user_id, _get_row(session, current_user.id, target_user_id))


@router.post("/friend-request", response_model=UserRelationshipResponse)
async def send_friend_request(
    body: UserRelationshipActionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    target_user_id = body.target_user_id
    _require_target(session, current_user.id, target_user_id)
    now = datetime.utcnow()
    row = _get_row(session, current_user.id, target_user_id)
    if row and row.relationship_type == "blocked":
        raise HTTPException(status_code=409, detail="Cannot send friend request while blocked")
    if row and row.relationship_type == "friend":
        return _to_response(target_user_id, row)
    if row is None:
        p1, p2 = _pair(current_user.id, target_user_id)
        row = UserUser(
            user_id1=p1,
            user_id2=p2,
            relationship_type="friend_pending",
            action_user_id=current_user.id,
            created_at=now,
            updated_at=now,
        )
    else:
        row.relationship_type = "friend_pending"
        row.action_user_id = current_user.id
        row.updated_at = now
    session.add(row)
    # Respect recipient preference (defaults True).
    target = session.get(User, target_user_id)
    if target and getattr(target, "push_friend_requests_enabled", True):
        session.add(
            UserNotification(
                user_id=target_user_id,
                type=UserNotificationType.FRIEND_REQUEST_RECEIVED,
                actor_user_id=current_user.id,
                topic_id=None,
            )
        )
    session.commit()
    session.refresh(row)
    return _to_response(target_user_id, row)


@router.post("/friend-request/{target_user_id}/accept", response_model=UserRelationshipResponse)
async def accept_friend_request(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    _require_target(session, current_user.id, target_user_id)
    row = _get_row(session, current_user.id, target_user_id)
    if row is None or row.relationship_type != "friend_pending" or row.action_user_id == current_user.id:
        raise HTTPException(status_code=404, detail="No incoming friend request found")
    row.relationship_type = "friend"
    row.action_user_id = current_user.id
    row.updated_at = datetime.utcnow()
    session.add(row)
    # Respect recipient preference (defaults True).
    target = session.get(User, target_user_id)
    if target and getattr(target, "push_friend_requests_enabled", True):
        session.add(
            UserNotification(
                user_id=target_user_id,
                type=UserNotificationType.FRIEND_REQUEST_ACCEPTED,
                actor_user_id=current_user.id,
                topic_id=None,
            )
        )
    session.commit()
    session.refresh(row)
    return _to_response(target_user_id, row)


@router.post("/friend-request/{target_user_id}/reject", response_model=UserRelationshipResponse)
async def reject_friend_request(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    _require_target(session, current_user.id, target_user_id)
    row = _get_row(session, current_user.id, target_user_id)
    if row is None or row.relationship_type != "friend_pending" or row.action_user_id == current_user.id:
        raise HTTPException(status_code=404, detail="No incoming friend request found")
    session.delete(row)
    session.commit()
    return UserRelationshipResponse(target_user_id=target_user_id, relationship_type="none")


@router.post("/friend-request/{target_user_id}/cancel", response_model=UserRelationshipResponse)
async def cancel_friend_request(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    _require_target(session, current_user.id, target_user_id)
    row = _get_row(session, current_user.id, target_user_id)
    if row is None or row.relationship_type != "friend_pending" or row.action_user_id != current_user.id:
        raise HTTPException(status_code=404, detail="No outgoing friend request found")
    session.delete(row)
    session.commit()
    return UserRelationshipResponse(target_user_id=target_user_id, relationship_type="none")


@router.post("/friend/{target_user_id}/remove", response_model=UserRelationshipResponse)
async def remove_friend(
    target_user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    _require_target(session, current_user.id, target_user_id)
    row = _get_row(session, current_user.id, target_user_id)
    if row is None or row.relationship_type != "friend":
        raise HTTPException(status_code=404, detail="No friendship found")
    session.delete(row)
    session.commit()
    return UserRelationshipResponse(target_user_id=target_user_id, relationship_type="none")


@router.post("/block", response_model=UserRelationshipResponse)
async def block_user(
    body: UserRelationshipActionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    target_user_id = body.target_user_id
    _require_target(session, current_user.id, target_user_id)
    now = datetime.utcnow()
    row = _get_row(session, current_user.id, target_user_id)
    if row is not None and row.relationship_type == "blocked":
        # Prevent "block takeover": if the other user already owns the block,
        # keep that ownership so it cannot be bypassed by block->unblock.
        if row.action_user_id != current_user.id:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="You are blocked by this user",
            )
        # Idempotent self-block.
        return _to_response(target_user_id, row)
    if row is None:
        p1, p2 = _pair(current_user.id, target_user_id)
        row = UserUser(
            user_id1=p1,
            user_id2=p2,
            relationship_type="blocked",
            action_user_id=current_user.id,
            created_at=now,
            updated_at=now,
        )
    else:
        row.relationship_type = "blocked"
        row.action_user_id = current_user.id
        row.updated_at = now
    session.add(row)
    session.commit()
    session.refresh(row)
    return _to_response(target_user_id, row)


@router.post("/unblock", response_model=UserRelationshipResponse)
async def unblock_user(
    body: UserRelationshipActionRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    target_user_id = body.target_user_id
    _require_target(session, current_user.id, target_user_id)
    row = _get_row(session, current_user.id, target_user_id)
    if row is None or row.relationship_type != "blocked" or row.action_user_id != current_user.id:
        raise HTTPException(status_code=404, detail="No block found")
    session.delete(row)
    session.commit()
    return UserRelationshipResponse(target_user_id=target_user_id, relationship_type="none")


def are_users_blocked(session: Session, user_a_id: int, user_b_id: int) -> bool:
    """True if either user has blocked the other."""
    p1, p2 = _pair(user_a_id, user_b_id)
    row = session.exec(
        select(UserUser).where(
            UserUser.user_id1 == p1,
            UserUser.user_id2 == p2,
            UserUser.relationship_type == "blocked",
            or_(UserUser.action_user_id == user_a_id, UserUser.action_user_id == user_b_id),
        )
    ).first()
    return row is not None


def are_users_friends(session: Session, user_a_id: int, user_b_id: int) -> bool:
    p1, p2 = _pair(user_a_id, user_b_id)
    row = session.exec(
        select(UserUser).where(
            UserUser.user_id1 == p1,
            UserUser.user_id2 == p2,
            UserUser.relationship_type == "friend",
        )
    ).first()
    return row is not None


@router.get("/friends/me", response_model=list[int])
async def get_my_friend_ids(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    rows = session.exec(
        select(UserUser).where(
            UserUser.relationship_type == "friend",
            or_(
                UserUser.user_id1 == current_user.id,
                UserUser.user_id2 == current_user.id,
            ),
        )
    ).all()
    friend_ids: list[int] = []
    for row in rows:
        friend_ids.append(row.user_id2 if row.user_id1 == current_user.id else row.user_id1)
    return friend_ids


@router.get("/friends/me/list", response_model=LeaderboardResponse)
async def get_my_friends_list(
    page: int = Query(1, ge=1, description="Page number (1-based)"),
    page_size: int = Query(5, ge=1, le=100, description="Items per page"),
    offset: int = Query(0, ge=0, description="Skip this many items"),
    limit: int = Query(5, ge=1, le=100, description="Max items to return"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    rows = session.exec(
        select(UserUser).where(
            UserUser.relationship_type == "friend",
            or_(
                UserUser.user_id1 == current_user.id,
                UserUser.user_id2 == current_user.id,
            ),
        )
    ).all()

    friend_ids: list[int] = []
    for row in rows:
        friend_ids.append(row.user_id2 if row.user_id1 == current_user.id else row.user_id1)

    friends = []
    if friend_ids:
        friends = session.exec(
            select(User).where(User.id.in_(friend_ids)).order_by(User.username.asc())
        ).all()

    total = len(friends)
    start_idx = offset
    end_idx = min(offset + limit, total)
    page_size = limit
    page = (offset // limit) + 1 if limit else page
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    paginated_friends = friends[start_idx:end_idx]
    subscriber_ids = get_subscriber_user_ids(session, [u.id for u in paginated_friends])

    entries: list[LeaderboardEntry] = []
    for idx, user in enumerate(paginated_friends, start=start_idx + 1):
        entries.append(
            LeaderboardEntry(
                user=UserResponse(
                    id=user.id,
                    username=user.username,
                    email=user.email,
                    lang_native=user.lang_native,
                    lang_learning=user.lang_learning,
                    created_at=user.created_at.isoformat(),
                    full_name=user.full_name,
                    image_url=user.image_url,
                    leitner_interval_start=user.leitner_interval_start,
                    daily_goal=user.daily_goal,
                    is_subscriber=user.id in subscriber_ids,
                    is_admin=user.is_admin,
                    timezone=user.timezone,
                    trophy_write_count=getattr(user, "trophy_write_count", 0),
                    trophy_learn_count=getattr(user, "trophy_learn_count", 0),
                    trophy_graduate_count=getattr(user, "trophy_graduate_count", 0),
                ),
                count=0,
                rank=idx,
            )
        )

    return LeaderboardResponse(
        entries=entries,
        total=total,
        page=page,
        page_size=page_size,
        total_pages=total_pages,
    )
