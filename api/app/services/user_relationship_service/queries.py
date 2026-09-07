"""Row lookup, target validation, and response mapping for user relationships.

``UserUser`` stores one row per unordered user pair, with ``user_id1 <
user_id2``. ``action_user_id`` records who performed the current action, which is
what distinguishes an incoming from an outgoing request and who owns a block.
"""

from sqlmodel import Session, select

from app.core.exceptions import NotFoundError, ValidationError
from app.models.models import User
from app.models.user_user import UserUser
from app.schemas.user_relationship import UserRelationshipResponse

__all__ = [
    "no_relationship_response",
    "relationship_pair",
    "relationship_response",
    "get_relationship_row",
    "require_target_user",
]


def relationship_pair(a: int, b: int) -> tuple[int, int]:
    return (a, b) if a < b else (b, a)


def get_relationship_row(session: Session, a: int, b: int) -> UserUser | None:
    p1, p2 = relationship_pair(a, b)
    return session.exec(
        select(UserUser).where(UserUser.user_id1 == p1, UserUser.user_id2 == p2)
    ).first()


def require_target_user(session: Session, current_user_id: int, target_user_id: int) -> User:
    if target_user_id == current_user_id:
        raise ValidationError("Cannot perform this action on yourself")
    target = session.get(User, target_user_id)
    if target is None:
        raise NotFoundError("Target user not found")
    return target


def relationship_response(target_user_id: int, row: UserUser | None) -> UserRelationshipResponse:
    if row is None:
        return no_relationship_response(target_user_id)
    return UserRelationshipResponse(
        target_user_id=target_user_id,
        relationship_type=row.relationship_type,
        action_user_id=row.action_user_id,
        created_at=row.created_at,
        updated_at=row.updated_at,
    )


def no_relationship_response(target_user_id: int) -> UserRelationshipResponse:
    return UserRelationshipResponse(target_user_id=target_user_id, relationship_type="none")
