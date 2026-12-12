"""Lemma CRUD, scripts, generation, and editor mutations.

The names below load from ``service`` on first use, not when the package is imported: importing
a small module of it (``script``, ``versions``) must not load ``service``, which imports
grammar_breakdown_service, which imports those small modules (a circular import otherwise).
"""

from typing import Any

__all__ = [
    "ALLOWED_ENTRY_KINDS",
    "ALLOWED_GENDERS",
    "ALLOWED_POS_ENGLISH",
    "POS_ALIAS_TO_ENGLISH",
    "get_language_capabilities",
    "validate_llm_lemma_data",
    "create_or_update_lemma_from_llm_data",
    "validate_language_codes",
]


def __getattr__(name: str) -> Any:
    if name in __all__:
        from app.services.lemma_service import service

        return getattr(service, name)
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")
