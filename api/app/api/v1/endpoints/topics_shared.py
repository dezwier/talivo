"""Compatibility re-export for topic shared helpers.

Topic-domain helpers now live under `app.services.topic_service`.
Keep this module as a thin shim to avoid breaking older imports.
"""

# pylint: disable=unused-import

from app.services.topic_service.shared import (
    TopicListPrecomputed,
    build_topic_response,
    get_first_owner_id_for_topic,
    is_accepted_share,
    owner_membership_effective_clause,
    precompute_topic_list_data,
    require_first_topic_owner,
    require_topic,
    user_can_view_topic,
    user_has_accepted_shared_access,
    user_is_first_owner,
    user_owns_topic,
)

__all__ = [
    "TopicListPrecomputed",
    "build_topic_response",
    "get_first_owner_id_for_topic",
    "is_accepted_share",
    "owner_membership_effective_clause",
    "precompute_topic_list_data",
    "require_first_topic_owner",
    "require_topic",
    "user_can_view_topic",
    "user_has_accepted_shared_access",
    "user_is_first_owner",
    "user_owns_topic",
]
