"""Flashcard HTML export template tests."""

from app.services.flashcard_service.html_export import (
    render_flashcards_html,
    render_flashcards_html_a4,
)

_SAMPLE_IMAGE_B64 = (
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
)


def _sample_side(**overrides):
    base = {
        "flag_base64": None,
        "image_base64": _SAMPLE_IMAGE_B64,
        "phrase": "hello",
        "ipa": "həˈloʊ",
        "description": "a greeting",
        "language_code": "en",
        "attribution": "Photo credit",
        "caption_date": "22-05-2026",
    }
    base.update(overrides)
    return base


def test_render_flashcards_html_a7_includes_image_and_flex_layout():
    sides = [_sample_side(), _sample_side(phrase="world")]
    html = render_flashcards_html(sides)

    assert 'class="card-image"' in html
    assert _SAMPLE_IMAGE_B64 in html
    # Regression guard: 1×1 A7 pages must grow the card via flex, not only % heights.
    assert ".card-page > .card-border-wrap" in html
    assert "flex: 1 1 0" in html
    assert ".card-page .card-inner-content" in html


def test_render_flashcards_html_a4_includes_image():
    sides = [_sample_side(), _sample_side(phrase="world")]
    html = render_flashcards_html_a4(sides)

    assert 'class="card-image"' in html
    assert _SAMPLE_IMAGE_B64 in html
    assert 'class="a4-sheet"' in html


def test_render_flashcards_html_shows_ipa_metadata_line():
    sides = [
        _sample_side(
            ipa="ɦœys",
            ipa_metadata_line="/ɦœys/ · n. · het · noun",
        ),
    ]
    html = render_flashcards_html(sides)

    assert 'class="card-ipa"' in html
    assert "/ɦœys/ · n. · het · noun" in html
    assert "/ɦœys//" not in html
