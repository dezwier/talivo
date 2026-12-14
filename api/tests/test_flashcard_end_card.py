"""The end card: how to practise in boxes, in the native language of the cards."""
import json

import pytest

from app.services.flashcard_service.end_card import (
    SCHEDULE,
    _l10n_dir,
    end_card_for,
    end_card_strings,
)

ARBS = sorted(_l10n_dir().glob("end_card_*.arb"))


def _keys(path):
    return {k for k in json.loads(path.read_text(encoding="utf-8")) if not k.startswith("@")}


def test_the_app_languages_and_the_biggest_have_an_arb():
    langs = {p.stem.split("_")[-1] for p in ARBS}
    assert {"de", "en", "es", "it", "lt", "nl", "pt"} <= langs  # the app's own
    assert {"zh", "hi", "fr", "ar", "bn", "ru", "ur", "id", "jp"} <= langs  # most spoken


def test_right_to_left_and_unspaced_scripts():
    ar = end_card_for({"native": {"code": "ar"}})
    assert ar["rtl"] and not ar["letter_spaced"] and ar["lang"] == "ar"
    zh = end_card_for({"native": {"code": "zh"}})
    assert not zh["rtl"] and not zh["letter_spaced"]
    ru = end_card_for({"native": {"code": "ru"}})
    assert ru["letter_spaced"] and ru["boxes"][0]["label"] == "Новые"
    other = end_card_for({"native": {"code": "xh"}})  # no arb: English, ltr
    assert other["lang"] == "en" and not other["rtl"]


@pytest.mark.parametrize("path", ARBS, ids=lambda p: p.stem)
def test_every_arb_has_every_key_and_seven_weekdays(path):
    assert _keys(path) == _keys(_l10n_dir() / "end_card_en.arb")
    assert len(end_card_strings(path.stem.split("_")[-1])["endCardWeekdays"].split()) == 7


def test_native_language_with_english_fallback():
    assert end_card_strings("nl")["endCardNew"] == "Nieuw"
    assert end_card_strings("xh") == end_card_strings("en")  # no Xhosa arb
    assert end_card_strings(None)["endCardTitle"] == "How to practise"


def test_end_card_follows_the_native_side():
    card = end_card_for({"native": {"code": "de"}, "logo_base64": "logo"})
    assert card["t"]["endCardMissedItAction"] == "Zwei Fächer zurück."
    assert card["weekdays"][0] == "Mo" and card["logo_base64"] == "logo"
    assert [b["label"] for b in card["boxes"]] == ["Neu", "1", "2", "3", "4", "5"]
    assert end_card_for(None) is None


def test_schedule_box_one_daily_and_each_box_at_most_as_often_as_the_one_before():
    due = [sum(1 for d in row if d) for row in SCHEDULE[1:]]
    assert due[0] == 7 and due == sorted(due, reverse=True)


def test_the_end_cards_back_introduces_the_app_in_the_native_language():
    back = end_card_for({"native": {"code": "nl"}, "logo_base64": "logo"})["back"]
    assert back["is_title_card_back"] and back["logo_base64"] == "logo"
    assert back["intro"]["title"] == "Leer elke taal, kaart per kaart"
    assert back["intro"]["lang"] == "nl" and len(back["intro"]["screens"]) == 3
    assert end_card_for({"native": {"code": "ar"}})["back"]["intro"]["rtl"] is True


def test_the_qr_code_is_inline_svg_without_a_fixed_size():
    from app.services.flashcard_service.back_card import back_card, qr_svg

    svg = qr_svg()
    assert svg.startswith("<svg ") and 'viewBox="0 0 29 29"' in svg and "width=" not in svg
    assert back_card("logo")["intro"] is None  # the title card's back: logo and code only
