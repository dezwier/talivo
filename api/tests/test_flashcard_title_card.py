"""The title card's data: the deck's topic, both languages, the mosaic."""
import re

from app.services.flashcard_service.title_card import (
    MOSAIC_TILES,
    build_title_card_data,
    deck_topic,
)


def _sides(topics, n=8, image="img"):
    sides = []
    for i in range(n):
        names = topics(i)
        # As build_sides gives them: the native side (the card's front), then the learning one.
        sides.append({"language_code": "en", "language_name": "English (British)", "flag_base64": "en-flag",
                      "image_base64": f"{image}{i}" if image else None, "topic_names": names})
        sides.append({"language_code": "es", "language_name": "Spanish", "flag_base64": "es-flag",
                      "image_base64": None, "topic_names": names})
    return sides


def test_topic_most_cards_share():
    sides = _sides(lambda i: ["Food", "Kitchen"] if i < 6 else ["Animals"])
    assert deck_topic(sides) == "Food"  # ties break on the name


def test_no_topic_when_under_half():
    sides = _sides(lambda i: [f"Topic {i}"])
    assert deck_topic(sides) is None
    assert build_title_card_data(sides)["topic"] is None


def test_languages_and_flags():
    card = build_title_card_data(_sides(lambda i: ["Food"]))
    assert card["learning"] == {"code": "es", "name": "Spanish", "flag_base64": "es-flag"}
    assert card["native"]["name"] == "English (British)"  # the full name, variant included
    assert card["card_count"] == 8 and card["topic"] == "Food"


def test_mosaic_repeats_photos_to_fill():
    tiles = build_title_card_data(_sides(lambda i: []))["tiles"]
    assert len(tiles) == MOSAIC_TILES and all(tiles) and set(tiles) == {f"img{i}" for i in range(8)}
    assert build_title_card_data(_sides(lambda i: [], image=None))["tiles"] == [None] * MOSAIC_TILES


def test_the_earliest_photos_sit_in_the_most_visible_tiles():
    """Tile 8 (second row, third across) shows whole on both card shapes: the first card's."""
    sides = _sides(lambda i: [], n=40)
    upright = build_title_card_data(sides)["tiles"]
    assert [upright[t] for t in (8, 9, 10, 14)] == ["img0", "img1", "img2", "img3"]
    assert upright[29] == "img29"  # the last tile is out of view
    on_its_side = build_title_card_data(sides, landscape=True)["tiles"]
    assert [on_its_side[t] for t in (8, 14, 9, 13)] == ["img0", "img1", "img2", "img3"]


def test_none_under_six_cards_or_not_asked():
    assert build_title_card_data(_sides(lambda i: [], n=5)) is None
    assert build_title_card_data(_sides(lambda i: []), include_title_card=False) is None


def test_sent_topic_heads_the_card_when_the_cards_have_it():
    sides = _sides(lambda i: ["A1.1 Vocab", "Home"] if i < 2 else ["Home"])
    card = build_title_card_data(sides, topic="A1.1 Vocab")
    assert card["topic"] == "A1.1 Vocab"
    assert (card["topic_level"], card["topic_rest"]) == ("A1.1", "Vocab")


def test_sent_topic_the_cards_lack_is_ignored():
    sides = _sides(lambda i: ["Home"])
    card = build_title_card_data(sides, topic="Someone's private topic")
    assert card["topic"] == "Home" and card["topic_level"] is None


def test_a7_export_starts_with_title_and_guide_and_ends_with_the_app():
    from app.services.flashcard_service.html_export import render_flashcards_html

    sides = _sides(lambda i: ["Home"])
    title = build_title_card_data(sides)
    html = render_flashcards_html(sides, title_card=title, closing=title["closing"])
    assert html.count('class="card-page"') == 2 * 8 + 6
    first_card, last_card = html.index('class="card-text"'), html.rindex('class="card-text"')
    # Title, the app, the guide (boxes, then the week), the cards, the app, the logo.
    intro = [m.start() for m in re.finditer("tc-back--intro\"", html)]
    assert len(intro) == 2 and intro[0] < html.index('class="tc ec ec--front"')
    assert html.index('class="tc ec ec--front"') < html.index('class="tc ec ec--back"') < first_card
    assert last_card < intro[1] < html.index('class="tc-back-logo"')
    assert html.count('class="tc-back-logo"') == 1 and html.count('class="ec-week"') == 1
    assert html.count('class="tc-qr') == 3 and html.count("learnfromdata.ai/talivo") == 3
    assert html.count('class="tci-phone ') == 6


def test_a4_sheets_put_each_extra_card_back_to_back():
    from app.services.flashcard_service.html_export import _chunk_sides_for_a4

    sides = _sides(lambda i: ["Home"])
    title = build_title_card_data(sides)
    sheets = _chunk_sides_for_a4(sides, title_card=title)
    fronts = [s for f, _ in sheets for s in f]
    assert fronts[0] is title and fronts[1]["face"] == "front" and fronts[10]["intro"]
    backs = sheets[0][1]  # the two rows swap for the flip: the first row's backs come second
    assert backs[4] is title["back"] and backs[5]["face"] == "back"
    assert sheets[1][1][6] is title["closing"]["back"] and not sheets[1][1][6]["intro"]


def test_languages_are_centred_under_the_topic():
    """Both languages get an equal column, so the swap arrow sits under the topic's centre."""
    from app.services.flashcard_service.html_export import render_flashcards_html

    sides = _sides(lambda i: ["Home"], n=1)
    html = render_flashcards_html(sides, title_card=build_title_card_data(sides), landscape=True)
    assert "grid-template-columns: minmax(0, 1fr) auto minmax(0, 1fr);" in html


def test_mosaic_prints_in_one_piece():
    """Chromium's print moves a row of tiles that crosses the page's edge down, which left a
    bare strip in the landscape card's photos; size containment keeps the wall whole."""
    from app.services.flashcard_service.html_export import render_flashcards_html

    sides = _sides(lambda i: ["Home"])
    html = render_flashcards_html(sides, title_card=build_title_card_data(sides), landscape=True)
    mosaic = html[html.index(".tc-mosaic {"):]
    assert "contain: size;" in mosaic[: mosaic.index("}")]


def test_mosaic_takes_the_earliest_cards_that_have_a_photo():
    """A card without a photo is passed over for the next one; the order is the export's."""
    sides = _sides(lambda i: [], n=40)
    for i in (0, 3):  # the first and fourth card have no photo
        sides[2 * i]["image_base64"] = None
    tiles = build_title_card_data(sides)["tiles"]
    expected = [f"img{i}" for i in range(40) if i not in (0, 3)][:MOSAIC_TILES]
    assert sorted(tiles) == sorted(expected) and tiles[8] == "img1"


def test_the_print_loads_photos_for_the_earliest_cards_that_have_one(monkeypatch):
    """render_pdf_in_parts attaches the mosaic's photos past cards that have none."""
    import asyncio

    from app.services.flashcard_service import html_export

    sides = _sides(lambda i: [], n=40, image=None)
    for i, side in enumerate(sides):
        side["concept_id"] = i // 2 + 1
    have = {cid: f"/assets/{cid}.jpg" for cid in range(1, 41) if cid not in (1, 4)}
    asked: list[list[int]] = []

    def attach(session, picked):
        asked.append([s["concept_id"] for s in picked])

    async def no_print(htmls):
        return []

    monkeypatch.setattr(html_export, "concept_image_asset_paths", lambda session, ids: have)
    monkeypatch.setattr(html_export, "attach_images", attach)
    monkeypatch.setattr(html_export, "html_chunks_to_pdf_chromium", no_print)
    monkeypatch.setattr(html_export, "fit_and_merge_pdfs", lambda printed, *a: b"")
    asyncio.run(html_export.render_pdf_in_parts(None, sides, include_title_card=True))

    assert asked[0] == [cid for cid in range(1, 41) if cid not in (1, 4)][:MOSAIC_TILES]


def test_the_guide_front_shows_what_to_do_with_a_card_and_the_three_steps():
    from app.services.flashcard_service.html_export import render_flashcards_html

    sides = _sides(lambda i: ["Home"])
    title = build_title_card_data(sides, landscape=True)
    html = render_flashcards_html(sides, title_card=title, landscape=True)
    front = html[html.index('class="tc ec ec--front"'):html.index('class="tc ec ec--back"')]
    # Knew it above the boxes, missed it below; then the boxes to get, the first day, every day.
    assert front.index("Knew it?") < front.index('class="ec-diagram"') < front.index("Missed it?")
    steps = re.findall(r'ec-badge--step">(\d)</span><span>([^<]+)<', front)
    assert [n for n, _ in steps] == ["1", "2", "3"]
    assert steps[0][1] == "Get 6 boxes, or one box with 5 dividers."
    assert steps[1][1].startswith("Put every card in New.") and steps[2][1].startswith("Every day, test yourself")
