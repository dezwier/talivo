"""The backs of an export's title card and end card.

Drawn by ``_title_card_back_content.html``. The title card's back is the logo on the brand
gradient with a small QR code under it. The end card's back introduces the app: a line of
text, three screens of the app and the same QR code, larger. Its text is in the cards'
native language (``introTitle`` and ``introScan`` in the end card's arb files).

The QR code is a file (``assets/images/brand/talivo_qr.svg``), made once with segno for
``APP_URL`` (version 3, error correction Q); make it again when the address changes.
"""
import base64
import logging
import re
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)

# Talivo's page: what the app is, with the links to both stores.
APP_URL = "https://learnfromdata.ai/talivo"
APP_URL_LABEL = "learnfromdata.ai/talivo"
# The screens on the intro, left to right; the middle one stands in front.
INTRO_SCREENS = ("intro_home.jpg", "intro_card.jpg", "intro_course.jpg")


def _brand_dir() -> Path:
    return Path(__file__).resolve().parents[3] / "assets" / "images" / "brand"


@lru_cache(maxsize=1)
def qr_svg() -> str:
    """The QR code as inline SVG (dark modules only, no margin), or "" without the file."""
    try:
        svg = (_brand_dir() / "talivo_qr.svg").read_text(encoding="utf-8")
    except OSError as e:
        logger.warning("QR code not found: %s", e)
        return ""
    # crispEdges: no hairlines between the modules in print.
    return re.sub(r"<svg ", '<svg shape-rendering="crispEdges" ', svg, count=1)


@lru_cache(maxsize=1)
def _screens() -> List[str]:
    screens = []
    for name in INTRO_SCREENS:
        try:
            screens.append(base64.b64encode((_brand_dir() / name).read_bytes()).decode("ascii"))
        except OSError as e:
            logger.warning("Intro screen %s not found: %s", name, e)
    return screens


def back_card(logo_base64: Optional[str], end_card: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """The back of the title card, or with ``end_card`` (its strings and script) the intro."""
    back: Dict[str, Any] = {
        "is_title_card_back": True,
        "logo_base64": logo_base64,
        "qr_svg": qr_svg(),
        "url_label": APP_URL_LABEL,
        "intro": None,
    }
    screens = _screens()
    if end_card and len(screens) == len(INTRO_SCREENS):
        t = end_card["t"]
        back["intro"] = {
            "title": t["introTitle"],
            "scan": t["introScan"],
            "screens": screens,
            "lang": end_card["lang"],
            "rtl": end_card["rtl"],
        }
    return back
