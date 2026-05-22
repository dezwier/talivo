"""
Concept service facade.

Submodules:
- :mod:`.crud` — concept CRUD, listing, counts, response shaping.
- :mod:`.deletion` — cascading delete (commit / no-commit / owned-only variants).
- :mod:`.quotas` — daily concept + grammar-breakdown limits, weekly export limit.
- :mod:`.acl` — `user_can_edit_*` and `validate_user_*` helpers.
- :mod:`.time_windows` — `user_today_utc_range`, `user_this_week_utc_range`.

Every public name is re-exported here so existing
``from app.services.concept_service import …`` lines keep working without
changes; new code is encouraged to import from the submodule it needs.
"""
from .acl import (
    user_can_edit_concept,
    user_can_edit_topic,
    user_can_generate_lemma_for_concept,
    validate_user_can_assign_to_topics,
    validate_user_owns_topics,
)
from .crud import (
    NOT_GIVEN,
    create_concept_response,
    create_concept_with_topics,
    get_concept_by_id,
    get_concept_count_with_lemmas_for_languages,
    get_concepts_by_term,
    get_concepts_paginated,
    get_total_concept_count,
    populate_concept_topic_ids,
    update_concept_logic,
)
from .deletion import (
    delete_concept_and_associated_resources,
    delete_concept_and_associated_resources_no_commit,
    delete_concept_owned_resources_only,
)
from .quotas import (
    get_daily_ai_image_caption_count,
    get_daily_ai_image_caption_limit,
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    get_daily_grammar_breakdown_count,
    get_daily_grammar_breakdown_limit,
    get_weekly_export_count,
    get_weekly_export_limit,
    log_ai_image_caption_for_quota,
    log_concept_creation_for_quota,
    log_flashcard_export,
    log_grammar_breakdown_for_quota,
)
from .time_windows import (
    user_this_week_utc_range,
    user_today_utc_range,
)

__all__ = [
    # acl
    "user_can_edit_concept",
    "user_can_edit_topic",
    "user_can_generate_lemma_for_concept",
    "validate_user_can_assign_to_topics",
    "validate_user_owns_topics",
    # crud
    "NOT_GIVEN",
    "create_concept_response",
    "create_concept_with_topics",
    "get_concept_by_id",
    "get_concept_count_with_lemmas_for_languages",
    "get_concepts_by_term",
    "get_concepts_paginated",
    "get_total_concept_count",
    "populate_concept_topic_ids",
    "update_concept_logic",
    # deletion
    "delete_concept_and_associated_resources",
    "delete_concept_and_associated_resources_no_commit",
    "delete_concept_owned_resources_only",
    # quotas
    "get_daily_ai_image_caption_count",
    "get_daily_ai_image_caption_limit",
    "get_daily_concept_creation_count",
    "get_daily_concept_limit",
    "get_daily_grammar_breakdown_count",
    "get_daily_grammar_breakdown_limit",
    "get_weekly_export_count",
    "get_weekly_export_limit",
    "log_ai_image_caption_for_quota",
    "log_concept_creation_for_quota",
    "log_flashcard_export",
    "log_grammar_breakdown_for_quota",
    # time_windows
    "user_this_week_utc_range",
    "user_today_utc_range",
]
