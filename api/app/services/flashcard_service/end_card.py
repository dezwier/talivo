"""The end card of a flashcard export: how to practise the deck in Leitner boxes.

Printed after the last card when the export has a title card; drawn by
``_end_card_content.html``; its back (``back_card.py``) introduces the app. Its text is in the learner's native language (the back of the
cards), from ``app/l10n/end_card/end_card_<lang>.arb``: one per language the app has; any
other language, or a missing key, falls back to English.
"""
import base64
import json
import logging
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, List, Optional

from app.services.flashcard_service.back_card import back_card

logger = logging.getLogger(__name__)

FALLBACK_LANGUAGE = "en"
# Written right to left.
RTL_LANGUAGES = {"ar", "fa", "ur", "he", "ps", "sd", "ku"}

# The boxes on paper: the app's new bin, then 1 to 5. Right: one box up. Wrong: two
# boxes back, never below New.
BOX_COLOURS = ["#8a979d", "#38434c", "#41594f", "#4c7660", "#62a079", "#86c27e"]

# Which boxes to practise on which weekday (Monday first): box 1 daily, box 2 three times a
# week, box 3 twice, box 4 once, box 5 every other Sunday. New: a few cards each day.
# "new" draws a hollow dot, "half" a half one (every other week).
SCHEDULE: List[List[str]] = [
    ["new"] * 7,                                   # New
    ["due"] * 7,                                   # box 1
    ["due", "", "due", "", "due", "", ""],         # box 2
    ["", "due", "", "", "", "due", ""],            # box 3
    ["", "", "", "due", "", "", ""],               # box 4
    ["", "", "", "", "", "", "half"],              # box 5
]


def _l10n_dir() -> Path:
    return Path(__file__).resolve().parents[2] / "l10n" / "end_card"


@lru_cache(maxsize=None)
def _arb(lang: str) -> Dict[str, str]:
    path = _l10n_dir() / f"end_card_{lang}.arb"
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        logger.warning("Could not read %s: %s", path, e)
        return {}
    return {k: v for k, v in data.items() if not k.startswith("@") and isinstance(v, str)}


def end_card_strings(language_code: Optional[str]) -> Dict[str, str]:
    """The end card's text in this language; English where it has no arb or no key."""
    lang = (language_code or "").strip().lower()[:2]
    return {**_arb(FALLBACK_LANGUAGE), **_arb(lang)}


@lru_cache(maxsize=1)
def _arabic_font_base64() -> str:
    """Noto Sans Arabic: the print worker's system fonts do not join Arabic letters."""
    path = Path(__file__).resolve().parents[3] / "assets" / "fonts" / "NotoSansArabic-Regular.ttf"
    try:
        return base64.b64encode(path.read_bytes()).decode("ascii")
    except OSError:
        logger.warning("Arabic font not found: %s", path)
        return ""


def _has_arb(lang: str) -> bool:
    return bool(_arb(lang))


def _letter_spaced(text: str) -> bool:
    """Spaced capitals (the eyebrows) only in Latin, Greek and Cyrillic: tracking pulls
    joined scripts (Arabic, Devanagari) apart and does nothing for CJK."""
    return all(ord(c) < 0x0530 for c in text)


def end_card_for(title_card: Optional[Dict[str, Any]]) -> Optional[Dict[str, Any]]:
    """The end card for an export with this title card (None without one).

    In the native language of the cards (the title card's ``native``). Its back (``back``)
    introduces the app, in the same language.
    """
    if not title_card:
        return None
    code = ((title_card.get("native") or {}).get("code") or "").strip().lower()[:2]
    lang = code if _has_arb(code) else FALLBACK_LANGUAGE
    t = end_card_strings(lang)
    weekdays = (t.get("endCardWeekdays") or "").split()
    if len(weekdays) != 7:
        weekdays = end_card_strings(FALLBACK_LANGUAGE)["endCardWeekdays"].split()
    labels = [t["endCardNew"]] + [str(n) for n in range(1, 6)]
    card = {
        "is_end_card": True,
        "logo_base64": title_card.get("logo_base64"),
        "t": t,
        "lang": lang,
        "rtl": lang in RTL_LANGUAGES,
        # Embedded only for the languages that need it (240 KB).
        "font_arabic_base64": _arabic_font_base64() if lang in RTL_LANGUAGES else "",
        "letter_spaced": _letter_spaced(t["endCardEyebrow"] + t["endCardWeekTitle"]),
        "weekdays": weekdays,
        "boxes": [
            {"label": label, "colour": colour, "days": days, "is_new": i == 0}
            for i, (label, colour, days) in enumerate(zip(labels, BOX_COLOURS, SCHEDULE))
        ],
    }
    card["back"] = back_card(card["logo_base64"], end_card=card)
    return card
