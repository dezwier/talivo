"""The guide card of a flashcard export: how to practise the deck in Leitner boxes.

The second card of an export with a title card. Front: the boxes and how a card moves
between them. Back: which boxes to practise on which day. Drawn by
``_guide_card_content.html`` (``face``: front or back). Its text is in the learner's native
language (the back of the cards), from ``app/l10n/end_card/end_card_<lang>.arb``: one per
language the app has; any other language, or a missing key, falls back to English. The
same files hold the text of the app cards (``back_card.py``).
"""
import base64
import json
import logging
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)

FALLBACK_LANGUAGE = "en"
# Written right to left.
RTL_LANGUAGES = {"ar", "fa", "ur", "he", "ps", "sd", "ku"}

# The boxes on paper: the app's new bin, then 1 to 5. Right: one box up. Wrong: two
# boxes back, never below New.
BOX_COLOURS = ["#9a8f86", "#3a2416", "#6b4320", "#8a5a24", "#b07a2a", "#dcab42"]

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


def guide_card_for(native_code: Optional[str], logo_base64: Optional[str] = None) -> Dict[str, Any]:
    """The guide card in the native language of the cards (English without an arb)."""
    code = (native_code or "").strip().lower()[:2]
    lang = code if _has_arb(code) else FALLBACK_LANGUAGE
    t = end_card_strings(lang)
    weekdays = (t.get("endCardWeekdays") or "").split()
    if len(weekdays) != 7:
        weekdays = end_card_strings(FALLBACK_LANGUAGE)["endCardWeekdays"].split()
    labels = [t["endCardNew"]] + [str(n) for n in range(1, 6)]
    return {
        "is_guide_card": True,
        "face": "front",
        "logo_base64": logo_base64,
        "t": t,
        "lang": lang,
        "rtl": lang in RTL_LANGUAGES,
        # Embedded once per page, only for the languages that need it (240 KB).
        "font_arabic_base64": _arabic_font_base64() if lang in RTL_LANGUAGES else "",
        "letter_spaced": _letter_spaced(t["endCardEyebrow"] + t["endCardTitle"]),
        "weekdays": weekdays,
        "boxes": [
            {"label": label, "colour": colour, "days": days, "is_new": i == 0}
            for i, (label, colour, days) in enumerate(zip(labels, BOX_COLOURS, SCHEDULE))
        ],
    }


def guide_faces(guide: Dict[str, Any]) -> Dict[str, Dict[str, Any]]:
    """The guide's two sides: the boxes (front) and the week (back)."""
    return {"front": {**guide, "face": "front"}, "back": {**guide, "face": "back"}}
