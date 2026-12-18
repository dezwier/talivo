"""Tests for text utility helpers."""

from app.utils.text_utils import ensure_description_capitalized


def test_ensure_description_capitalized_lowercase_lead():
    assert ensure_description_capitalized("a short definition") == "A short definition"


def test_ensure_description_capitalized_after_leading_quote():
    assert ensure_description_capitalized('"a quoted definition"') == '"A quoted definition"'


def test_ensure_description_capitalized_preserves_already_capitalized():
    assert ensure_description_capitalized("Already capitalized") == "Already capitalized"
