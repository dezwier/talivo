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


def test_word_prompt_carries_the_card_meaning_and_asks_for_an_object():
    from app.services.prompt_service import build_grammar_breakdown_user_prompt

    prompt = build_grammar_breakdown_user_prompt(
        "skambinti", "lt", "en", "word", meaning="call - to give somebody a particular name"
    )
    assert 'Headword (Lithuanian): "skambinti"\nMeaning (English): call - to give' in prompt
    assert '{"notes": [' in prompt and "2–4" in prompt


def test_batch_prompt_lists_every_item_once_after_the_rules():
    from app.services.prompt_service import build_grammar_breakdown_batch_prompt

    prompt = build_grammar_breakdown_batch_prompt(
        [(7, "Sala", "island - land surrounded by water"), (8, "Už", None)],
        entry_kind="word", phrase_language_code="lt", explanation_language_code="en",
    )
    rules, body = prompt.split(_GRAMMAR_BREAKDOWN_SOURCE_DELIM)
    assert '"items"' in rules and '"notes"' in rules
    assert body.index("### item 7") < body.index("### item 8")
    assert "Meaning (English): island" in body and body.count("Meaning (English)") == 1


def test_parse_llm_breakdown_rejects_empty_and_placeholder_answers():
    import pytest

    from app.services.grammar_breakdown_service.service import parse_llm_breakdown

    for bad in ({"notes": []}, {"notes": "placeholder"}, None):
        with pytest.raises(ValueError):
            parse_llm_breakdown(bad, "word")
    good = {"notes": [{"feature": " Usage ", "explanation": "x"}, {"feature": "", "explanation": "y"}]}
    assert parse_llm_breakdown(good, "word") == [{"feature": "Usage", "explanation": "x"}]
    groups = [{"word_group": "labas rytas", "explanation": "greeting"}]
    assert parse_llm_breakdown({"groups": groups}, "sentence") == groups


def test_split_breakdown_batch_answer_keys_lists_by_id():
    from app.services.grammar_breakdown_service.batch import split_breakdown_batch_answer

    answer = {"items": [{"id": 7, "notes": [1]}, {"id": "8", "notes": [2]}, {"notes": [3]}, "x"]}
    assert split_breakdown_batch_answer(answer, "word") == {7: [1], 8: [2]}
    assert split_breakdown_batch_answer({"items": [{"id": 9, "groups": [4]}]}, "sentence") == {9: [4]}


def test_lithuanian_aspect_guidance_is_selective_and_word_only():
    from app.services.prompt_service import build_grammar_breakdown_batch_prompt, build_lemma_static_user_prefix

    for code, kind in [("lt", "word"), ("lt", "sentence"), ("ru", "word")]:
        lemma = build_lemma_static_user_prefix(target_language=code, scripts=[], entry_kind=kind)
        single = build_grammar_breakdown_user_prompt("valgyti", code, "nl", kind)
        batch = build_grammar_breakdown_batch_prompt(
            [(1, "valgyti", "eat")], entry_kind=kind, phrase_language_code=code, explanation_language_code="nl",
        )
        for prompt in [lemma, single, batch]:
            assert ("valgyti / suvalgyti" in prompt) == (code == "lt" and kind == "word")
        assert ("include every common imperfective" in lemma) == (code == "ru")
