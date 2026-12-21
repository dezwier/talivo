"""Flashcard HTML export template tests."""

from datetime import datetime
from types import SimpleNamespace

from app.services.flashcard_service.card_meta import card_meta_text
from app.services.flashcard_service.html_export import (
    _chunk_sides_for_a4,
    render_a4_sheets,
    render_flashcards_html,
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
        "topics": ["Animals · noun"],
        "meta_text": "22-05-2026",
    }
    base.update(overrides)
    return base


def _render_a4(sides, landscape=False):
    return render_a4_sheets(_chunk_sides_for_a4(sides, landscape=landscape), landscape=landscape)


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


def test_render_flashcards_html_shows_topic_line_and_separator():
    html = render_flashcards_html([_sample_side()])

    assert 'class="card-meta"' in html
    assert "Animals · noun" in html
    assert "22-05-2026" in html
    assert "card-meta-dot" in html
    assert 'class="card-separator"' in html
    # Topic line first, then the word.
    assert html.index('class="card-meta"') < html.index('class="card-phrase"')


def test_render_flashcards_html_without_topics_or_date_has_no_topic_line():
    html = render_flashcards_html([_sample_side(topics=[], meta_text=None)])

    assert 'class="card-meta"' not in html
    assert 'class="card-separator"' not in html


def test_card_meta_text_follows_the_app_card():
    dated = SimpleNamespace(attribution=None, photo_created_at=datetime(2025, 3, 12))
    assert card_meta_text(dated) == "12-03-2025"
    credited = SimpleNamespace(attribution=" Jane Doe ", photo_created_at=datetime(2025, 3, 12))
    assert card_meta_text(credited) == "Jane Doe"
    assert card_meta_text(SimpleNamespace(attribution="", photo_created_at=None)) is None


def test_render_a4_sheets_includes_image():
    sides = [_sample_side(), _sample_side(phrase="world")]
    html = _render_a4(sides)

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
    from app.services.flashcard_service import card_images as hx

    buf = io.BytesIO()
    Image.new("RGB", (2400, 1800), "red").save(buf, format="WEBP")
    monkeypatch.setattr(hx, "object_storage_enabled", lambda: True)
    monkeypatch.setattr(hx, "get_object_bytes", lambda path: buf.getvalue())

    def no_http(url):
        raise AssertionError(f"unexpected HTTP fetch {url}")

    monkeypatch.setattr(hx, "download_image", no_http)

    images = hx.load_concept_images(
        [(Concept(id=7, term="x", image_mtime=1), [])], {7: "/assets/7/gpt-image-1.webp"}
    )

    import base64

    with Image.open(io.BytesIO(base64.b64decode(images[7]))) as im:
        assert im.format == "JPEG"
        assert max(im.size) == hx._PRINT_IMAGE_MAX_PX


def test_landscape_a7_turns_the_page_and_mirrors_the_backs():
    sides = [_sample_side(), _sample_side(phrase="world"), _sample_side(phrase="cat"), _sample_side(phrase="kat")]
    html = render_flashcards_html(sides, landscape=True)

    # A7 on its side, same 3 mm bleed. The card is not wider than the page (Chromium would
    # shrink it to fit and leave a white strip along the bottom) but a hair taller.
    assert "size: 111mm 80mm" in html
    assert "width: 111mm;" in html and "height: calc(80mm + 0.3px);" in html
    assert 'class="card-page ls"' in html
    # Sides alternate front, back: each back has its photo on the other side.
    assert html.count('class="card-page ls ls--mirror"') == 2
    # The photo is sized to the text once the fonts are in.
    assert "window.talivoFitLandscape" in html
    assert "document.fonts.ready.then(window.talivoFitLandscape)" in html
    # The flag stands on its own line above the word, larger than on a portrait card.
    assert ".ls .card-phrase .card-flag {\n      display: block;" in html
    # The title card leaves more room between the topic and the flags than portrait does.
    assert ".ls .tc-rule { margin: 3.4mm auto 5.2mm; }" in html


def test_portrait_a7_has_no_landscape_parts():
    html = render_flashcards_html([_sample_side()])

    assert "size: 80mm 111mm" in html
    assert " ls" not in html.split("<body>")[1]
    assert "talivoFitLandscape" not in html


def test_landscape_a4_stands_upright_and_swaps_the_back_columns():
    names = [f"w{i}" for i in range(4)]
    sides = []
    for n in names:
        sides += [_sample_side(phrase=n), _sample_side(phrase=n.upper())]
    html = _render_a4(sides, landscape=True)

    assert "size: A4 portrait" in html
    assert "grid-template-columns: repeat(2, calc(var(--card-w) * var(--card-scale)))" in html
    assert "grid-template-rows: repeat(4, calc(var(--card-h) * var(--card-scale)))" in html
    assert "--card-w: 105mm" in html and "--card-h: 74mm" in html
    assert ".a4-sheet-backs .card { transform: none; }" in html
    backs = html.split('class="a4-sheet a4-sheet-backs"')[1]
    order = [n.upper() for n in names]
    found = sorted(order, key=lambda n: backs.index(f"<span>{n}</span>"))
    # Row 1 holds W1, W0; row 2 holds W3, W2: a long-edge flip puts each behind its front.
    assert found == ["W1", "W0", "W3", "W2"]


def test_back_columns_swap_in_each_row_of_two():
    from app.services.flashcard_service.html_export import _mirror_grid_cols_for_back_2x4

    assert _mirror_grid_cols_for_back_2x4(list("abcdefgh")) == list("badcfehg")
    assert _mirror_grid_cols_for_back_2x4(list("abc")) == list("bac")


def test_a4_sheets_leave_white_room_to_cut_around_every_card():
    for landscape, sheet in ((False, ("297mm", "210mm")), (True, ("210mm", "297mm"))):
        html = _render_a4([_sample_side(), _sample_side(phrase="x")], landscape=landscape)
        css = html.split("<style>")[1]
        assert "gap: 4mm" in css
        assert "justify-content: center" in css and "align-content: center" in css
        assert f"width: {sheet[0]}" in css and f"height: {sheet[1]}" in css
        # Eight A7 cards need all of A4: drawn a little smaller, so 4 mm gaps and >= 5 mm margins fit.
        scale = float(css.split("--card-scale: ")[1].split(";")[0])
        w, h = (105, 74) if landscape else (74, 105)
        cols, rows = (2, 4) if landscape else (4, 2)
        page_w, page_h = (210, 297) if landscape else (297, 210)
        assert (page_w - cols * w * scale - (cols - 1) * 4) / 2 >= 5
        assert (page_h - rows * h * scale - (rows - 1) * 4) / 2 >= 5
        assert html.count('<div class="card-fit">') == 2  # one card: its front and its back


def test_flags_print_without_a_shadow():
    """A blurred shadow prints as a masked image: phone PDF viewers draw it as a grey box."""
    import re

    html = render_flashcards_html([_sample_side(), _sample_side(phrase="kat")], landscape=True)
    rules = re.findall(r"\.(?:card|tc)-flag \{[^}]*\}", html)
    assert rules and not any("box-shadow" in r for r in rules)


def test_cards_glow_in_their_photos_colours():
    """Behind the text: a field made of the card's own photo (_card_field.html), on A7
    pages and A4 sheets, in both orientations; the photo fades into it, not into white."""
    sides = [_sample_side(), _sample_side(phrase="world")]
    for html in (
        render_flashcards_html(sides),
        render_flashcards_html(sides, landscape=True),
        _render_a4(sides),
        _render_a4(sides, landscape=True),
    ):
        assert "window.talivoPaintFields" in html
        assert ".card--field .card-text { background: transparent; }" in html
        assert "mask-image: linear-gradient(" in html


def test_title_never_breaks_inside_a_word_and_body_text_is_inter():
    """The title card's topic steps its font down instead of breaking "Saturda / y"
    (_title_fit.html, run again by pdf_print); word cards set their topic line,
    description and example in Inter."""
    sides = [_sample_side(), _sample_side(phrase="world")]
    for html in (
        render_flashcards_html(sides),
        render_flashcards_html(sides, landscape=True),
        _render_a4(sides),
        _render_a4(sides, landscape=True),
    ):
        assert "window.talivoFitTitles" in html
        assert "font-family: 'Body Card'" in html
        assert "font-family: 'Body Card', 'Nunito Card'" in html


def test_a_pack_card_shows_its_position_bottom_right():
    html = render_flashcards_html([_sample_side(pack_position=3)])

    assert '<span class="card-position">#3</span>' in html
    # Inside the cut line, in the bottom right corner, and quiet.
    style = html[html.index(".card-position {"):]
    style = style[: style.index("}")]
    assert "position: absolute" in style
    assert "right: calc(var(--bleed) + var(--safe))" in style
    assert "bottom:" in style


def test_a_card_without_a_place_in_a_pack_shows_no_position():
    html = render_flashcards_html([_sample_side()])

    assert 'class="card-position"' not in html


def test_the_a4_sheet_shows_positions_too():
    html = _render_a4([_sample_side(pack_position=12), _sample_side(pack_position=12)])

    assert '<span class="card-position">#12</span>' in html


def test_chromium_prints_unhinted_so_small_text_keeps_even_letter_spacing():
    """Hinted (Linux's default), each letter's width snaps to a whole pixel: uneven gaps."""
    from app.services.flashcard_service.pdf_print import CHROMIUM_ARGS

    assert "--font-render-hinting=none" in CHROMIUM_ARGS


def test_card_text_is_escaped_never_markup():
    """A card's text is its user's: tags in it print as text, they are not part of the page."""
    evil = '<script>alert(1)</script><iframe src="http://x"></iframe>'
    for html in (
        render_flashcards_html([_sample_side(phrase=evil, description=evil, example_sentence=evil, topics=[evil])]),
        _render_a4([_sample_side(phrase=evil, description=evil)]),
    ):
        assert "<script>alert(1)" not in html
        assert "<iframe" not in html
        assert "&lt;script&gt;alert(1)" in html
