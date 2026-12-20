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
        [(7, "Sala", "island - land surrounded by water", None), (8, "Už", None, None)],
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
    from app.services.lemma_service.word_details import variant_note
    from app.services.prompt_service import build_grammar_breakdown_batch_prompt

    word = {"pos": "verb", "variant_kind": "perfective", "variant_text": "suvalgyti"}
    note = variant_note("lt", word)
    assert note and note.text == "suvalgyti"
    assert variant_note("lt", {**word, "pos": "noun"}) is None
    assert variant_note("ru", word) is None
    assert variant_note("lt", {**word, "variant_kind": "vehicle"}) is None
    single = build_grammar_breakdown_user_prompt("valgyti", "lt", "nl", "word", note=note)
    assert "suvalgyti" in single
    batch = build_grammar_breakdown_batch_prompt(
        [(1, "valgyti", "eat", note), (2, "katė", "cat", None)],
        entry_kind="word", phrase_language_code="lt", explanation_language_code="nl",
    )
    assert batch.count("suvalgyti") == 1
    assert batch.count(note.rule.note) == 1
    assert batch.index("### item 1") < batch.index("suvalgyti") < batch.index("### item 2")
