"""Lemma word metadata display helpers."""

from app.models.enums import LemmaEntryKind, LemmaGender
from app.models.lemma_word import LemmaWord
from app.utils.lemma_word_display import (
    format_ipa_for_display,
    lemma_ipa_and_word_metadata_line,
    lemma_word_metadata_line,
)


def test_format_ipa_for_display_wraps_normalized_ipa():
    assert format_ipa_for_display("  ɦœys  ") == "/ɦœys/"
    assert format_ipa_for_display(None) is None


def test_lemma_word_metadata_line_joins_gender_article_pos():
    word = LemmaWord(
        lemma_id=1,
        pos="noun",
        gender=LemmaGender.NEUTER,
        article="het",
    )
    line = lemma_word_metadata_line(word, show_gender=True, show_article=True)
    assert line == "n. · het · noun"


def test_lemma_word_metadata_line_respects_visibility_flags():
    word = LemmaWord(
        lemma_id=1,
        pos="noun",
        gender=LemmaGender.MASCULINE,
        article="de",
    )
    assert lemma_word_metadata_line(word, show_gender=False, show_article=True) == "de · noun"
    assert lemma_word_metadata_line(word, show_gender=True, show_article=False) == "m. · noun"
