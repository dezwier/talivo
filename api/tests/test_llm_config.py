"""Offline checks for the rendered prompts. Never call a provider here."""

import re

import pytest
import yaml

from app.llm_config import LANGUAGE_CODE_TO_NAME, _Loader
from app.services.course_service.catalog_prompt import (
    LEVELS,
    build_course_catalog_prompt,
)
from app.services.lemma_service.generation_batch import build_batch_prompt
from app.services.lemma_service.generation_context import LemmaGenerationContext
from app.services.lemma_service.word_details import _BASE, _RULES
from app.services.prompt_service import (
    build_grammar_breakdown_batch_prompt,
    build_grammar_breakdown_user_prompt,
    build_lemma_static_user_prefix,
    generate_description_from_phrase_prompt,
    generate_ipa_from_phrase_prompt,
)


def test_yaml_keys_are_unambiguous():
    with pytest.raises(ValueError, match="Duplicate"):
        yaml.load("lt: {noun: a, noun: b}", Loader=_Loader)
    with pytest.raises(ValueError, match="Quote"):
        yaml.load("no: Norwegian", Loader=_Loader)
    assert LANGUAGE_CODE_TO_NAME["no"] == "Norwegian"
    assert LANGUAGE_CODE_TO_NAME["on"].startswith("Old Norse")
    assert set(_RULES) | set(_BASE) <= LANGUAGE_CODE_TO_NAME.keys()


def _rendered(text):
    assert not re.findall(r"\{[a-z_]+\}", text)


@pytest.mark.parametrize("kind,key", [("word", "notes"), ("sentence", "groups")])
def test_breakdown_has_one_response_format(kind, key):
    single = build_grammar_breakdown_user_prompt("猫", "jp", "lt", kind)
    batch = build_grammar_breakdown_batch_prompt(
        [(7, "猫", None, None)], entry_kind=kind,
        phrase_language_code="jp", explanation_language_code="lt",
    )
    for prompt in (single, batch):
        _rendered(prompt)
        assert "Japanese" in prompt and "Lithuanian" in prompt
        assert prompt.count("Return ONLY") == 1
        assert f'"{key}"' in prompt
        assert ("contiguous spans" in prompt) == (kind == "sentence")
        assert ("etymology" in prompt) == (kind == "word")
    assert '"items"' not in single and '"items"' in batch


def test_render_every_variety_and_both_lemma_paths():
    for code in LANGUAGE_CODE_TO_NAME:
        for pos in ("verb", None):
            ctx = LemmaGenerationContext(term="run", word_type=pos)
            prefix = build_lemma_static_user_prefix(
                target_language=code, scripts=[{"script_code": "latin", "script_name": "Latin", "is_default": True}],
                entry_kind=ctx.entry_kind, word_types={pos} if pos else set(),
            )
            batch = build_batch_prompt(prefix, [(5, ctx)], code)
            _rendered(batch)
            assert batch.count('"items"') == 1
            assert ("lemma_word" in batch) == bool(pos)
            assert ("dictionary headword" in batch) == bool(pos)
            assert ("complete phrase" in batch) == (pos is None)
        _rendered(generate_description_from_phrase_prompt("test", code))
        _rendered(generate_ipa_from_phrase_prompt("test", code))


def test_catalog_levels_and_topups_render():
    for level in LEVELS:
        for existing in ([], ["syntax.questions.one"]):
            text = build_course_catalog_prompt(
                native_name="German", learning_name="Mandarin Chinese", level=level,
                count=100, earlier_names=[], level_names=existing,
            )
            _rendered(text)
            assert ('"after"' in text) == bool(existing)
            assert "definite_lo" not in text


def test_prompt_versions_follow_the_relevant_instructions(monkeypatch):
    from dataclasses import replace

    from app.llm_config import versions as v
    from app.services import prompt_service
    from app.services.course_service import card_prompt, catalog_prompt

    def lemma(code, pos):
        return v.lemma_version(code, LemmaGenerationContext("test", word_type=pos), True, False)

    verb = lemma("lt", "verb")
    noun = lemma("lt", "noun")
    sentence = lemma("lt", None)
    other = lemma("de", "verb")
    breakdown = v.breakdown_version("lt", "en", "word", None)
    groups = v.breakdown_version("lt", "en", "sentence", None)
    a1, b1 = v.catalog_version("A1"), v.catalog_version("B1")
    card, batch = v.card_version(), v.card_version("batch")
    assert v.prompt_status(None) == "untracked"
    assert v.prompt_status(verb) == "current"
    assert verb == v.lemma_version("lt", LemmaGenerationContext("eat", word_type="verb"), True, False)
    try:
        monkeypatch.setitem(_RULES["lt"], "verb", replace(_RULES["lt"]["verb"], forms="new forms"))
        monkeypatch.setitem(prompt_service._BREAKDOWNS, "word", "new notes")
        monkeypatch.setitem(catalog_prompt._CATALOG["levels"], "A1", "new intro")
        monkeypatch.setattr(card_prompt, "_ENTRY", "new batch entry")
        v._version.cache_clear()  # simulate a worker restart
        for stale in (verb, breakdown, a1, batch):
            assert v.prompt_status(stale) == "outdated"
        for unchanged in (noun, sentence, other, groups, b1, card):
            assert v.prompt_status(unchanged) == "current"
    finally:
        v._version.cache_clear()


def test_classify_prompt_and_its_version_stand_apart_from_the_lemmas(monkeypatch):
    from app.llm_config import versions as v
    from app.services.lemma_service import classification
    from app.services.lemma_service.service import ALLOWED_POS_ENGLISH

    prompt = classification.build_classify_prompt("look up", "To search for information")
    _rendered(prompt)
    allowed = re.search(r'"pos": "(.*?)" or null', prompt).group(1).split(" | ")
    assert sorted(allowed) == sorted(ALLOWED_POS_ENGLISH)
    assert "look up" in prompt and "To search for information" in prompt
    assert prompt.count("Return ONLY") == 1

    lemmas = [
        v.lemma_version("lt", LemmaGenerationContext("test", word_type=pos), True, False)
        for pos in ("verb", "noun", None)
    ]
    classify = v.classify_version()
    assert v.prompt_status(classify) == "current"
    try:
        monkeypatch.setitem(classification._CLASSIFY, "role", "new role")
        v._version.cache_clear()  # simulate a worker restart
        assert v.prompt_status(classify) == "outdated"
        assert {v.prompt_status(lemma) for lemma in lemmas} == {"current"}
    finally:
        v._version.cache_clear()
