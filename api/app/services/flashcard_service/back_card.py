"""The app cards of an export: Talivo's logo, a QR code to its page, and what the app is.

Drawn by ``_title_card_back_content.html``. Three of them go with a title card:

- the title card's back (``start``): a line of text, three screens of the app, the QR code;
- the last card's front (``end``): the same with another line and the screens in another order;
- the last card's back (no intro): the logo on the brand gradient, a small QR code under it.

The text is in the cards' native language (``introTitle``, ``introTitleEnd`` and
``introScan`` in the guide card's arb files).

The QR code is a file (``assets/images/brand/talivo_qr.svg``), made once with segno for
``APP_URL`` (version 3, error correction Q); make it again when the address changes.
"""
import base64
import logging
import re
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, Optional

logger = logging.getLogger(__name__)

# Talivo's page: what the app is, with the links to both stores.
APP_URL = "https://learnfromdata.ai/talivo"
APP_URL_LABEL = "learnfromdata.ai/talivo"
# The screens on each intro, left to right; the middle one stands in front.
INTRO_SCREENS = {
    "start": ("intro_home.jpg", "intro_card.jpg", "intro_course.jpg"),
    "end": ("intro_course.jpg", "intro_home.jpg", "intro_card.jpg"),
}
_INTRO_TITLE = {"start": "introTitle", "end": "introTitleEnd"}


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


@lru_cache(maxsize=None)
def _screen(name: str) -> Optional[str]:
    try:
        return base64.b64encode((_brand_dir() / name).read_bytes()).decode("ascii")
    except OSError as e:
        logger.warning("Intro screen %s not found: %s", name, e)
        return None


def app_card(
    logo_base64: Optional[str],
    guide: Optional[Dict[str, Any]] = None,
    intro: Optional[str] = None,
) -> Dict[str, Any]:
    """An app card: logo and code, or with ``intro`` (``start`` or ``end``) the app in one
    look, in the language of ``guide`` (the guide card: its strings and script)."""
    card: Dict[str, Any] = {
        "is_app_card": True,
        "logo_base64": logo_base64,
        "qr_svg": qr_svg(),
        "url_label": APP_URL_LABEL,
        "intro": None,
    }
    if intro and guide:
        screens = [_screen(name) for name in INTRO_SCREENS[intro]]
        if all(screens):
            t = guide["t"]
            card["intro"] = {
                "title": t[_INTRO_TITLE[intro]],
                "scan": t["introScan"],
                "screens": screens,
                "lang": guide["lang"],
                "rtl": guide["rtl"],
            }
    return card
