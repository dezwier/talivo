"""Unit tests for grammar breakdown prompt variants."""

from app.services.prompt_service import (
    _GRAMMAR_BREAKDOWN_SOURCE_DELIM,
    build_grammar_breakdown_static_user_prefix,
    build_grammar_breakdown_user_prompt,
)


def test_grammar_breakdown_prompt_static_before_phrase():
    static = build_grammar_breakdown_static_user_prefix(
        entry_kind="word",
        phrase_language_code="de",
        explanation_language_code="en",
    )
    p = build_grammar_breakdown_user_prompt(
        "haus",
        "de",
        "en",
        entry_kind="word",
    )
    delim_idx = p.index(_GRAMMAR_BREAKDOWN_SOURCE_DELIM)
    assert p[:delim_idx] == static
    dynamic = p[delim_idx + len(_GRAMMAR_BREAKDOWN_SOURCE_DELIM) :]
    assert dynamic.strip() == 'Headword (German): "haus"'
    assert "haus" not in static

