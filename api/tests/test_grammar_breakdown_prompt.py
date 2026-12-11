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



def test_breakdown_accepts_list_wrapped_in_object():
    from app.services.grammar_breakdown_service.service import _unwrap_list

    notes = [{"feature": "Usage", "explanation": "x"}]
    assert _unwrap_list({"notes": notes}) is notes
    assert _unwrap_list(notes) is notes
    assert _unwrap_list({"a": [], "b": []}) == {"a": [], "b": []}


def test_word_prompt_asks_for_usage_and_etymology_not_only_grammar():
    from app.services.prompt_service import build_grammar_breakdown_user_prompt

    prompt = build_grammar_breakdown_user_prompt("bank", "nl", "en", "word")
    for topic in ("typical usage", "etymology", "homonyms", "false friends"):
        assert topic in prompt
