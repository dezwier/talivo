"""Friend-request and block rules behind the /user-relationships endpoints."""

from app.services.user_relationship_service.blocking import block_user, unblock_user
from app.services.user_relationship_service.friend_requests import (
    accept_friend_request,
    cancel_friend_request,
    reject_friend_request,
    remove_friend,
    send_friend_request,
)
from app.services.user_relationship_service.friends import (
    build_friends_leaderboard,
    list_friend_ids,
)
from app.services.user_relationship_service.queries import (
    get_relationship_row,
    no_relationship_response,
    relationship_pair,
    relationship_response,
    require_target_user,
)

__all__ = [
    "accept_friend_request",
    "block_user",
    "build_friends_leaderboard",
    "cancel_friend_request",
    "get_relationship_row",
    "list_friend_ids",
    "no_relationship_response",
    "reject_friend_request",
    "relationship_pair",
    "relationship_response",
    "remove_friend",
    "require_target_user",
    "send_friend_request",
    "unblock_user",
]
