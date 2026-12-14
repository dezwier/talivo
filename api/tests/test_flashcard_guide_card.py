"""The guide card (how to practise in boxes) and the app cards, in the cards' native language."""
import json

import pytest

from app.services.flashcard_service.back_card import app_card, qr_svg
from app.services.flashcard_service.guide_card import (
    SCHEDULE,
    _l10n_dir,
    end_card_strings,
    guide_card_for,
    guide_faces,
)

ARBS = sorted(_l10n_dir().glob("end_card_*.arb"))


def _keys(path):
    return {k for k in json.loads(path.read_text(encoding="utf-8")) if not k.startswith("@")}


def test_the_app_languages_and_the_biggest_have_an_arb():
    langs = {p.stem.split("_")[-1] for p in ARBS}
    assert {"de", "en", "es", "it", "lt", "nl", "pt"} <= langs  # the app's own
    assert {"zh", "hi", "fr", "ar", "bn", "ru", "ur", "id", "jp"} <= langs  # most spoken


def test_right_to_left_and_unspaced_scripts():
    ar = guide_card_for("ar")
    assert ar["rtl"] and not ar["letter_spaced"] and ar["lang"] == "ar"
    zh = guide_card_for("zh")
    assert not zh["rtl"] and not zh["letter_spaced"]
    ru = guide_card_for("ru")
    assert ru["letter_spaced"] and ru["boxes"][0]["label"] == "Новые"
    other = guide_card_for("xh")  # no arb: English, ltr
    assert other["lang"] == "en" and not other["rtl"]


@pytest.mark.parametrize("path", ARBS, ids=lambda p: p.stem)
def test_every_arb_has_every_key_and_seven_weekdays(path):
    assert _keys(path) == _keys(_l10n_dir() / "end_card_en.arb")
    assert len(end_card_strings(path.stem.split("_")[-1])["endCardWeekdays"].split()) == 7


def test_native_language_with_english_fallback():
    assert end_card_strings("nl")["endCardNew"] == "Nieuw"
    assert end_card_strings("xh") == end_card_strings("en")  # no Xhosa arb
    assert end_card_strings(None)["endCardTitle"] == "How to practise"


def test_guide_card_follows_the_native_side_and_has_two_faces():
    card = guide_card_for("de", "logo")
    assert card["t"]["endCardMissedItAction"] == "Zwei Fächer zurück."
    assert card["weekdays"][0] == "Mo" and card["logo_base64"] == "logo"
    assert [b["label"] for b in card["boxes"]] == ["Neu", "1", "2", "3", "4", "5"]
    faces = guide_faces(card)
    assert faces["front"]["face"] == "front" and faces["back"]["face"] == "back"
    assert faces["back"]["is_guide_card"] and faces["back"]["boxes"] == card["boxes"]


def test_schedule_box_one_daily_and_each_box_at_most_as_often_as_the_one_before():
    due = [sum(1 for d in row if d) for row in SCHEDULE[1:]]
    assert due[0] == 7 and due == sorted(due, reverse=True)


def test_the_app_cards_introduce_the_app_in_the_native_language():
    guide = guide_card_for("nl", "logo")
    start, end = app_card("logo", guide, intro="start"), app_card("logo", guide, intro="end")
    assert start["is_app_card"] and start["logo_base64"] == "logo"
    assert start["intro"]["title"] == "Leer elke taal, kaart per kaart"
    assert end["intro"]["title"] == "Woorden, grammatica en gesprekken in één app"
    assert start["intro"]["lang"] == "nl" and len(start["intro"]["screens"]) == 3
    assert len(end["intro"]["screens"]) == 3 and end["intro"]["screens"] != start["intro"]["screens"]
    assert app_card(None, guide_card_for("ar"), intro="start")["intro"]["rtl"] is True


def test_the_qr_code_is_inline_svg_without_a_fixed_size():
    svg = qr_svg()
    assert svg.startswith("<svg ") and 'viewBox="0 0 29 29"' in svg and "width=" not in svg
    assert app_card("logo")["intro"] is None  # the logo card: logo and code only
