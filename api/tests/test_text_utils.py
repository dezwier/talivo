"""Tests for text utility helpers."""

from app.utils.text_utils import ensure_description_capitalized, unique_words_from_term


def test_ensure_description_capitalized_lowercase_lead():
    assert ensure_description_capitalized("a short definition") == "A short definition"


def test_ensure_description_capitalized_after_leading_quote():
    assert ensure_description_capitalized('"a quoted definition"') == '"A quoted definition"'


def test_ensure_description_capitalized_preserves_already_capitalized():
    assert ensure_description_capitalized("Already capitalized") == "Already capitalized"


def test_unique_words_from_term_splits_and_lowercases():
    assert unique_words_from_term("Hello World") == {"hello", "world"}
    assert unique_words_from_term("Hello hello") == {"hello"}
    assert unique_words_from_term("l'eau") == {"l", "eau"}
    assert unique_words_from_term(None) == set()
