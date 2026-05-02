"""Unit tests for grammar breakdown prompt variants."""

from app.services.prompt_service import generate_grammar_breakdown_prompt


def test_generate_grammar_breakdown_prompt_word_focuses_on_single_feature():
    p = generate_grammar_breakdown_prompt(
        phrase="haus",
        phrase_language_code="de",
        explanation_language_code="en",
        entry_kind="word",
    )
    assert "dictionary headword" in p.lower() or "single word" in p.lower()
    assert "interesting grammatical feature" in p.lower()
    assert "haus" in p
    assert "Split the phrase into sensible word groups" not in p


def test_generate_grammar_breakdown_prompt_phrase_splits_groups():
    p = generate_grammar_breakdown_prompt(
        phrase="ich gehe nach Hause",
        phrase_language_code="de",
        explanation_language_code="en",
        entry_kind="phrase",
    )
    assert "Split the phrase into sensible word groups" in p
    assert "interesting grammatical feature" not in p.lower()


def test_generate_grammar_breakdown_prompt_defaults_to_phrase_style():
    p = generate_grammar_breakdown_prompt(
        phrase="hello",
        phrase_language_code="en",
        explanation_language_code="fr",
    )
    assert "Split the phrase into sensible word groups" in p
