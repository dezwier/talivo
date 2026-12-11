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


def test_render_flashcards_html_a7_is_print_ready_with_bleed():
    sides = [_sample_side(), _sample_side(phrase="world")]
    html = render_flashcards_html(sides)

    assert 'class="card-image"' in html
    assert _SAMPLE_IMAGE_B64 in html
    # One A7 card per page plus 3 mm bleed on every side (80×111 mm).
    assert "size: 80mm 111mm" in html
    assert "--bleed: 3mm" in html
    # Photo grows to fill what the text leaves, like the app card.
    assert ".card-photo" in html and "flex: 1 1 auto" in html


def test_render_flashcards_html_shows_example_sentence():
    sides = [_sample_side(example_sentence="Hello, how are you?")]
    html = render_flashcards_html(sides)

    assert 'class="card-example"' in html
    assert "Hello, how are you?" in html


def test_render_flashcards_html_omits_empty_example_sentence():
    html = render_flashcards_html([_sample_side(example_sentence="")])

    assert 'class="card-example"' not in html


def test_render_flashcards_html_a4_includes_image():
    sides = [_sample_side(), _sample_side(phrase="world")]
    html = render_flashcards_html_a4(sides)

    assert 'class="card-image"' in html
    assert _SAMPLE_IMAGE_B64 in html
    assert 'class="a4-sheet"' in html
    assert "--bleed: 0mm" in html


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


def test_card_photo_comes_from_bucket_without_http(monkeypatch):
    """The export must not fetch /assets from its own API: it would wait on itself."""
    import io

    from PIL import Image

    from app.models.models import Concept
    from app.services.flashcard_service import html_export as hx

    buf = io.BytesIO()
    Image.new("RGB", (2400, 1800), "red").save(buf, format="WEBP")
    monkeypatch.setattr(hx, "object_storage_enabled", lambda: True)
    monkeypatch.setattr(hx, "get_object_bytes", lambda path: buf.getvalue())
    monkeypatch.setattr(hx, "get_concept_image_url", lambda *a, **k: "/assets/7.webp?v=1")

    def no_http(url):
        raise AssertionError(f"unexpected HTTP fetch {url}")

    monkeypatch.setattr(hx, "download_image", no_http)

    images = hx._load_concept_images([(Concept(id=7, term="x", image_mtime=1), [])])

    import base64

    with Image.open(io.BytesIO(base64.b64decode(images[7]))) as im:
        assert im.format == "JPEG"
        assert max(im.size) == hx._PRINT_IMAGE_MAX_PX
