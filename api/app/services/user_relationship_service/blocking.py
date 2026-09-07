"""Block and unblock, including block-ownership rules."""

from datetime import datetime

from sqlmodel import Session

from app.core.exceptions import ConflictError, NotFoundError
from app.models.user_user import UserUser
from app.schemas.user_relationship import UserRelationshipResponse
from app.services.user_relationship_service.queries import (
    get_relationship_row,
    no_relationship_response,
    relationship_pair,
    relationship_response,
    require_target_user,
)

__all__ = ["block_user", "unblock_user"]


def block_user(
    session: Session, current_user_id: int, target_user_id: int
) -> UserRelationshipResponse:
    require_target_user(session, current_user_id, target_user_id)
    now = datetime.utcnow()
    row = get_relationship_row(session, current_user_id, target_user_id)
    if row is not None and row.relationship_type == "blocked":
        # Prevent "block takeover": if the other user already owns the block,
        # keep that ownership so it cannot be bypassed by block->unblock.
        if row.action_user_id != current_user_id:
            raise ConflictError("You are blocked by this user")
        # Idempotent self-block.
        return relationship_response(target_user_id, row)
    if row is None:
        p1, p2 = relationship_pair(current_user_id, target_user_id)
        row = UserUser(
            user_id1=p1,
            user_id2=p2,
            relationship_type="blocked",
            action_user_id=current_user_id,
            created_at=now,
            updated_at=now,
        )
    else:
        row.relationship_type = "blocked"
        row.action_user_id = current_user_id
        row.updated_at = now
    session.add(row)
    session.commit()
    session.refresh(row)
    return relationship_response(target_user_id, row)


def unblock_user(
    session: Session, current_user_id: int, target_user_id: int
) -> UserRelationshipResponse:
    require_target_user(session, current_user_id, target_user_id)
    row = get_relationship_row(session, current_user_id, target_user_id)
    if row is None or row.relationship_type != "blocked" or row.action_user_id != current_user_id:
        raise NotFoundError("No block found")
    session.delete(row)
    session.commit()
    return no_relationship_response(target_user_id)
