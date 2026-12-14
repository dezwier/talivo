"""The title card of a flashcard export: a photo mosaic, the topic, both languages, the logo.

Drawn by ``_title_card_content.html``. It brings the export's other extra cards with it:

- ``back``: its own back, the app in one look (``back_card.py``);
- ``guide``: the second card, how to practise in boxes (``guide_card.py``), front and back;
- ``closing``: the last card, the app once more (front) and the logo (back).
"""
import base64
import logging
import re
from collections import Counter
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, List, Optional

from app.services.flashcard_service.back_card import app_card
from app.services.flashcard_service.guide_card import guide_card_for, guide_faces

logger = logging.getLogger(__name__)

# A title card only for 6 cards or more.
MIN_CARDS = 6
# Tiles in the mosaic; fewer photos repeat to fill it.
MOSAIC_TILES = 30
# The mosaic's tiles (6 across, 5 down, row by row) from the most visible to the least: the
# wall is tilted and cropped, and the panel covers its foot, so only two rows show whole.
# Measured in Chromium as the share of each tile left in view, for a portrait card and for
# a landscape one (whose wall is beside the panel). The earliest photos go to the first.
_TILES_BY_VISIBILITY = {
    False: [8, 9, 10, 14, 15, 13, 16, 7, 2, 1, 3, 22, 21, 11, 20, 4, 18,
            0, 5, 6, 12, 17, 19, 23, 24, 25, 26, 27, 28, 29],
    True: [8, 14, 9, 13, 15, 7, 20, 2, 19, 1, 3, 21, 10, 4,
           0, 5, 6, 11, 12, 16, 17, 18, 22, 23, 24, 25, 26, 27, 28, 29],
}
# A topic names the deck when at least this share of the cards has it.
TOPIC_SHARE = 0.5
# A CEFR level and the rest of the name: ``A1.1 Vocab`` -> ``A1.1``, ``Vocab``.
_LEVEL = re.compile(r"^([ABC][12](?:\.\d+)?)\s+(.+)$")


def _brand_dir() -> Path:
    return Path(__file__).resolve().parents[3] / "assets" / "images" / "brand"


@lru_cache(maxsize=None)
def _brand_image(filename: str) -> Optional[str]:
    path = _brand_dir() / filename
    try:
        return base64.b64encode(path.read_bytes()).decode("ascii")
    except OSError as e:
        logger.warning("Brand image %s not found: %s", filename, e)
        return None


def deck_topic(sides: List[Dict[str, Any]]) -> Optional[str]:
    """The topic most cards share, when at least half of them do."""
    fronts = sides[0::2]
    counts: Counter = Counter()
    for side in fronts:
        counts.update(set(side.get("topic_names") or []))
    if not counts:
        return None
    # Most cards first; the name breaks a tie, so the card does not change between prints.
    name, n = min(counts.items(), key=lambda kv: (-kv[1], kv[0]))
    return name if n >= TOPIC_SHARE * len(fronts) else None


def _language_name(name: Optional[str], code: str) -> str:
    """The language's full name (``Dutch (Vlaams)``), or its code when it has none."""
    return (name or "").strip() or code.upper()


def _topic_size(topic: str) -> str:
    """A size class for the topic: long names step down so they stay on two lines."""
    longest = max((len(w) for w in topic.split()), default=0)
    if len(topic) <= 14 and longest <= 9:
        return "xl"
    if len(topic) <= 24 and longest <= 12:
        return "l"
    if len(topic) <= 36 and longest <= 15:
        return "m"
    return "s"


def _card_topic(sides: List[Dict[str, Any]], topic: Optional[str]) -> Optional[str]:
    """The topic the export was made from, when its cards have it; else the one most share."""
    topic = (topic or "").strip()
    if topic and any(topic in (s.get("topic_names") or []) for s in sides[0::2]):
        return topic
    return deck_topic(sides)


def build_title_card_data(
    sides: List[Dict[str, Any]],
    include_title_card: bool = True,
    topic: Optional[str] = None,
    landscape: bool = False,
) -> Optional[Dict[str, Any]]:
    """The title card for these sides (front, back, front, back, ...), or None.

    None when not asked for or with fewer than ``MIN_CARDS`` cards. Photos: those of the
    first ``MOSAIC_TILES`` cards that have one (``image_base64``), so the cards that come
    earliest in the export's order (a pack's numbers, a sentence deck's dates); the
    languages from the first card's two sides (the native one first, as on the cards).
    ``topic``: the name of the topic the app exported, used when the cards have it.
    ``landscape``: the card lies on its side, which shows other tiles of the mosaic.
    """
    if not include_title_card or not sides:
        return None
    num_cards = len(sides) // 2
    if num_cards < MIN_CARDS:
        return None
    photos = [s["image_base64"] for s in sides[0::2] if s.get("image_base64")][:MOSAIC_TILES]
    # The earliest photo in the most visible tile, and so on; fewer photos repeat to fill.
    tiles: List[Optional[str]] = [None] * MOSAIC_TILES
    if photos:
        for rank, tile in enumerate(_TILES_BY_VISIBILITY[bool(landscape)]):
            tiles[tile] = photos[rank % len(photos)]
    native, learning = sides[0], sides[1]
    topic = _card_topic(sides, topic)
    level = _LEVEL.match(topic) if topic else None
    logo = _brand_image("talivo_logo.png")
    guide = guide_card_for(native.get("language_code"), logo)
    return {
        "is_title_card": True,
        "tiles": tiles,
        "card_count": num_cards,
        "topic": topic,
        "topic_size": _topic_size(topic) if topic else "xl",
        "topic_level": level.group(1) if level else None,
        "topic_rest": level.group(2) if level else None,
        "learning": {
            "code": learning.get("language_code") or "",
            "name": _language_name(learning.get("language_name"), learning.get("language_code") or ""),
            "flag_base64": learning.get("flag_base64"),
        },
        "native": {
            "code": native.get("language_code") or "",
            "name": _language_name(native.get("language_name"), native.get("language_code") or ""),
            "flag_base64": native.get("flag_base64"),
        },
        "logo_base64": logo,
        "back": app_card(logo, guide, intro="start"),
        "guide": guide_faces(guide),
        "closing": {"front": app_card(logo, guide, intro="end"), "back": app_card(logo)},
        "font_arabic_base64": guide["font_arabic_base64"],
    }
