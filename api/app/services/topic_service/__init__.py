"""Topic domain service helpers used by topic endpoints."""

# pylint: disable=unused-import

from .shared import (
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
from .quota import (
    get_owned_topic_count,
    get_topic_islands_limit,
)
from .read_queries import (
    build_topics_query,
    execute_topics_query,
    query_shared_by_me,
    query_shared_with_me,
    query_your_islands,
)

__all__ = [
    "get_owned_topic_count",
    "get_topic_islands_limit",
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
    "build_topics_query",
    "execute_topics_query",
    "query_shared_by_me",
    "query_shared_with_me",
    "query_your_islands",
]
