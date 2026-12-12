"""Fonts embedded (base64) in the flashcard export pages."""
import base64
import logging
from pathlib import Path
from typing import Dict, Optional

logger = logging.getLogger(__name__)


def _assets_fonts_dir() -> Path:
    return Path(__file__).resolve().parent.parent.parent.parent / "assets" / "fonts" / "tt_ramillas"


def _tengwar_fonts_dir() -> Path:
    return Path(__file__).resolve().parent.parent.parent.parent / "assets" / "fonts" / "tengwar"


def _load_tengwar_font_base64() -> Optional[str]:
    """Load Tengwar Annatar font for Elvish (Ring-style) script; return base64 or None."""
    path = _tengwar_fonts_dir() / "TengwarAnnatar.ttf"
    if not path.exists():
        logger.debug("Tengwar font not found: %s", path)
        return None
    try:
        with open(path, "rb") as f:
            return base64.b64encode(f.read()).decode("ascii")
    except OSError as e:
        logger.warning("Could not read Tengwar font %s: %s", path, e)
        return None


def _load_noto_sans_base64() -> Optional[str]:
    """Noto Sans: fallback for letters Inter lacks."""
    path = _assets_fonts_dir().parent / "NotoSans-Regular.ttf"
    if not path.exists():
        logger.debug("Noto Sans font not found: %s", path)
        return None
    try:
        with open(path, "rb") as f:
            return base64.b64encode(f.read()).decode("ascii")
    except OSError as e:
        logger.warning("Could not read Noto Sans font %s: %s", path, e)
        return None


def _load_inter_base64(filename: str) -> Optional[str]:
    """Inter (SIL OFL) for description and example lines: the open font closest to the
    iPhone system font the app shows them in."""
    path = _assets_fonts_dir().parent / "inter" / filename
    if not path.exists():
        logger.debug("Inter font not found: %s", path)
        return None
    try:
        with open(path, "rb") as f:
            return base64.b64encode(f.read()).decode("ascii")
    except OSError as e:
        logger.warning("Could not read Inter font %s: %s", path, e)
        return None


def _load_font_file_base64(folder: str, filename: str) -> Optional[str]:
    """Base64 of assets/fonts/<folder>/<filename>, or None."""
    path = _assets_fonts_dir().parent / folder / filename
    if not path.exists():
        logger.debug("Font not found: %s", path)
        return None
    try:
        return base64.b64encode(path.read_bytes()).decode("ascii")
    except OSError as e:
        logger.warning("Could not read font %s: %s", path, e)
        return None


def font_context() -> Dict[str, str]:
    """Embedded fonts shared by both page templates."""
    return {
        "font_ramillas_medium_base64": _load_font_base64("TT Ramillas Trial Medium.ttf") or "",
        "font_ramillas_bold_base64": _load_font_base64("TT Ramillas Trial Bold.ttf") or "",
        "font_tengwar_base64": _load_tengwar_font_base64() or "",
        "font_noto_sans_base64": _load_noto_sans_base64() or "",
        "font_inter_regular_base64": _load_inter_base64("Inter-Regular.ttf") or "",
        # Charis SIL (SIL OFL): every IPA sign; the same font as the app's IPA line.
        "font_charis_base64": _load_font_file_base64("charis_sil", "CharisSIL-Regular.ttf") or "",
        "font_inter_italic_base64": _load_inter_base64("Inter-Italic.ttf") or "",
    }


def _load_font_base64(filename: str) -> Optional[str]:
    """Load a TT Ramillas font file and return base64 for embedding, or None if not found."""
    path = _assets_fonts_dir() / filename
    if not path.exists():
        logger.debug("Font not found: %s", path)
        return None
    try:
        with open(path, "rb") as f:
            return base64.b64encode(f.read()).decode("ascii")
    except OSError as e:
        logger.warning("Could not read font %s: %s", filename, e)
        return None
