"""
Backward-compatible module alias for user lemma-script statistics endpoints.
"""

from app.api.v1.endpoints.user_lemma_stats import router  # noqa: F401

__all__ = ["router"]
