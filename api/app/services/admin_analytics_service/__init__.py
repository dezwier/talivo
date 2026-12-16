"""Admin analytics aggregations.

This package preserves the public ``app.services.admin_analytics_service``
import path. Submodules group queries by dashboard concern:

- ``exercises`` - exercise time-series and local-time-of-day breakdowns.
- ``_shared`` - private helpers (e.g. ``first_scalar_column``).
"""

from app.services.admin_analytics_service.exercises import (
    get_exercise_filter_dimensions,
    get_exercises_by_local_breakdown,
    get_exercises_over_time,
)

__all__ = [
    "get_exercise_filter_dimensions",
    "get_exercises_by_local_breakdown",
    "get_exercises_over_time",
]
