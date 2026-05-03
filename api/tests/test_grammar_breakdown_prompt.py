"""Unit tests for grammar breakdown prompt variants."""

from app.services.prompt_service import (
    generate_phrase_sentence_grammar_breakdown_prompt,
    generate_word_grammar_features_prompt,
)


def test_word_prompt_uses_feature_json_and_idea_categories():
    p = generate_word_grammar_features_prompt(
        phrase="haus",
        phrase_language_code="de",
        explanation_language_code="en",
    )
    assert "headword" in p.lower() or "dictionary" in p.lower()
    assert '"feature"' in p
    assert "3" in p or "three" in p.lower()
    assert "plural" in p.lower() or "conjugation" in p.lower()
    assert "false friend" in p.lower()
    assert "haus" in p
    assert "clause" not in p.lower()
    assert "word_group" not in p
    assert "both" in p.lower() and "feature" in p.lower() and "explanation" in p.lower()
    assert "english" in p.lower()
    assert "german" in p.lower()


def test_phrase_prompt_splits_groups_not_clauses():
    p = generate_phrase_sentence_grammar_breakdown_prompt(
        phrase="ich gehe nach Hause",
        phrase_language_code="de",
        explanation_language_code="en",
        entry_kind="phrase",
    )
    assert "word_group" in p
    assert "phrase" in p.lower() or "grammatical" in p.lower()
    assert "not necessarily" in p.lower()


def test_sentence_prompt_emphasizes_clauses():
    p = generate_phrase_sentence_grammar_breakdown_prompt(
        phrase="Ich weiß, dass er kommt.",
        phrase_language_code="de",
        explanation_language_code="en",
        entry_kind="sentence",
    )
    assert "clause" in p.lower()
    assert "word_group" in p


def test_defaults_entry_kind_treated_as_phrase_style():
    p = generate_phrase_sentence_grammar_breakdown_prompt(
        phrase="hello",
        phrase_language_code="en",
        explanation_language_code="fr",
        entry_kind=None,
    )
    assert "word_group" in p
    assert "subordinate" not in p.lower()
