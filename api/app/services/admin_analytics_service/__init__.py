"""Admin analytics aggregations.

This package preserves the public ``app.services.admin_analytics_service``
import path. Submodules group queries by dashboard concern:

- ``concepts`` - concept / lemma time-series and entry-kind distribution.
- ``exercises`` - exercise time-series and local-time-of-day breakdowns.
- ``grammar`` - grammar catalog / article aggregations.
- ``users`` - user signup time-series and language filter dimensions.
- ``_shared`` - private helpers (e.g. ``first_scalar_column``).
"""

from app.services.admin_analytics_service.concepts import (
    get_concepts_over_time,
    get_entry_kind_distribution,
    get_lemmas_by_language,
)
from app.services.admin_analytics_service.exercises import (
    get_exercise_filter_dimensions,
    get_exercises_by_local_breakdown,
    get_exercises_over_time,
)
from app.services.admin_analytics_service.grammar import (
    get_grammar_feature_lemma_counts,
    get_grammar_feature_user_grammar_read_seconds,
    get_grammar_lemma_dimensions,
    get_grammar_pair_overview,
    grammar_category_key,
)
from app.services.admin_analytics_service.users import (
    get_user_filter_dimensions,
    get_users_over_time,
)

__all__ = [
    "get_concepts_over_time",
    "get_entry_kind_distribution",
    "get_exercise_filter_dimensions",
    "get_exercises_by_local_breakdown",
    "get_exercises_over_time",
    "get_grammar_feature_lemma_counts",
    "get_grammar_feature_user_grammar_read_seconds",
    "get_grammar_lemma_dimensions",
    "get_grammar_pair_overview",
    "get_lemmas_by_language",
    "get_user_filter_dimensions",
    "get_users_over_time",
    "grammar_category_key",
]
