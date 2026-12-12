"""The title card of a flashcard export: a photo mosaic, the topic, both languages, the logo.

Drawn by ``_title_card_content.html`` (front) and ``_title_card_back_content.html`` (back).
"""
import base64
import logging
from collections import Counter
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)

# A title card only for 6 cards or more.
MIN_CARDS = 6
# Tiles in the mosaic; fewer photos repeat to fill it.
MOSAIC_TILES = 30
# A topic names the deck when at least this share of the cards has it.
TOPIC_SHARE = 0.5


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


def _short_language_name(name: Optional[str], code: str) -> str:
    """``English (British)`` -> ``English``: the flag already says which."""
    name = (name or "").strip()
    return (name.split(" (")[0].strip() or name) if name else code.upper()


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


def build_title_card_data(
    sides: List[Dict[str, Any]],
    include_title_card: bool = True,
) -> Optional[Dict[str, Any]]:
    """The title card for these sides (front, back, front, back, ...), or None.

    None when not asked for or with fewer than ``MIN_CARDS`` cards. Photos come from the
    first cards (their ``image_base64``); the languages from the first card's two sides.
    """
    if not include_title_card or not sides:
        return None
    num_cards = len(sides) // 2
    if num_cards < MIN_CARDS:
        return None
    photos = [s["image_base64"] for s in sides[0::2][:MOSAIC_TILES] if s.get("image_base64")]
    tiles: List[Optional[str]] = (
        [photos[i % len(photos)] for i in range(MOSAIC_TILES)] if photos else [None] * MOSAIC_TILES
    )
    learning, native = sides[0], sides[1]
    topic = deck_topic(sides)
    return {
        "is_title_card": True,
        "tiles": tiles,
        "card_count": num_cards,
        "topic": topic,
        "topic_size": _topic_size(topic) if topic else "xl",
        "learning": {
            "code": learning.get("language_code") or "",
            "name": _short_language_name(learning.get("language_name"), learning.get("language_code") or ""),
            "flag_base64": learning.get("flag_base64"),
        },
        "native": {
            "code": native.get("language_code") or "",
            "name": _short_language_name(native.get("language_name"), native.get("language_code") or ""),
            "flag_base64": native.get("flag_base64"),
        },
        "logo_base64": _brand_image("talivo_logo.png"),
        "mark_base64": _brand_image("talivo_mark.png"),
    }
