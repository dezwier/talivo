"""
Flashcard service utilities (text, images, flags). Used by HTML export.
"""
import html
import logging
from io import BytesIO
from pathlib import Path
from typing import Optional

import requests
from PIL import Image, ImageDraw

from app.core.config import settings
from app.services.image_service.service import get_image_path_from_url

logger = logging.getLogger(__name__)


# ============================================================================
# Placeholder for removed font registration (was ReportLab-only)
# ============================================================================
# Font registration (register_unicode_fonts, register_flashcard_fonts) was removed
# when switching from ReportLab PDF to HTML/WeasyPrint export.


# ============================================================================
# Text Utilities
# ============================================================================

def decode_html_entities(text: str) -> str:
    """Decode HTML entities in text."""
    if not text:
        return ""
    return html.unescape(text)


def contains_arabic_characters(text: str) -> bool:
    """Check if text contains Arabic characters."""
    if not text:
        return False
    # Arabic Unicode range: U+0600 to U+06FF
    return any('\u0600' <= char <= '\u06FF' for char in text)


def is_arabic_language(lang_code: str) -> bool:
    """Check if language code is Arabic."""
    return lang_code.lower() == 'ar'


def should_use_unicode_font(lang_code: str, text: str) -> bool:
    """Determine if Unicode font should be used for this text."""
    return is_arabic_language(lang_code) or contains_arabic_characters(text)


def process_arabic_text(text: str) -> str:
    """
    Process Arabic text for proper display (e.g. HTML/PDF).
    Reshapes Arabic characters and applies bidirectional text algorithm.
    """
    if not text:
        return text
    
    # Only process if text contains Arabic characters
    if not contains_arabic_characters(text):
        return text
    
    try:
        import arabic_reshaper
        from bidi.algorithm import get_display
        
        # Reshape Arabic text (handles character forms based on position)
        reshaped_text = arabic_reshaper.reshape(text)
        # Apply bidirectional algorithm for RTL display
        bidi_text = get_display(reshaped_text)
        logger.debug("Processed Arabic text: '%s' -> '%s'", text[:50], bidi_text[:50])
        return bidi_text
    except ImportError:
        logger.warning("arabic-reshaper or python-bidi not installed. Arabic text may not render correctly.")
        logger.warning("Install with: pip install arabic-reshaper python-bidi")
        return text
    except Exception as e:
        logger.warning("Failed to process Arabic text: %s", str(e))
        return text


# ============================================================================
# Image Utilities
# ============================================================================

def get_image_path(image_url: Optional[str]) -> Optional[Path]:
    """Get local file path for an image URL (/assets/…, optional ?v= cache buster)."""
    if not image_url:
        return None
    return get_image_path_from_url(image_url)


def _fetch_image_http(url: str) -> Optional[BytesIO]:
    response = requests.get(url, timeout=10)
    if response.status_code == 200:
        return BytesIO(response.content)
    return None


def download_image(url: str) -> Optional[BytesIO]:
    """Load an image from a local /assets path or absolute URL."""
    if not url:
        return None
    try:
        if url.startswith("/assets/"):
            path_part = url.split("?", 1)[0]
            try:
                image_path = get_image_path_from_url(url)
                if image_path and image_path.is_file():
                    return BytesIO(image_path.read_bytes())
            except Exception as local_err:
                logger.debug(
                    "Local image load failed for %s (%s); trying remote if configured",
                    url,
                    local_err,
                )

            # Images may live only on the web API volume (ASSETS_PUBLISH_BASE_URL).
            publish_base = (settings.assets_publish_base_url or "").strip().rstrip("/")
            if publish_base:
                remote = _fetch_image_http(f"{publish_base}{path_part}")
                if remote is not None:
                    return remote
            return None

        if url.startswith("http://") or url.startswith("https://"):
            return _fetch_image_http(url)

        return None
    except Exception as e:
        logger.warning("Failed to download image from %s: %s", url, str(e))
        return None


def get_language_flag_image_path(language_code: str) -> Optional[Path]:
    """Get local file path for a language flag image."""
    # Try multiple possible locations
    possible_paths = []
    
    # 1. Check configured assets_path (for production/Docker)
    if settings.assets_path:
        possible_paths.append(Path(settings.assets_path) / "images" / "languages" / f"{language_code.lower()}.png")
    
    # 2. Check local development path (relative to this file)
    api_root = Path(__file__).resolve().parents[3]
    possible_paths.append(api_root / "assets" / "images" / "languages" / f"{language_code.lower()}.png")
    
    # 3. Check alternative local paths
    possible_paths.append(Path("./assets") / "images" / "languages" / f"{language_code.lower()}.png")
    possible_paths.append(Path("../assets") / "images" / "languages" / f"{language_code.lower()}.png")
    
    # Try each path until we find one that exists
    for flag_path in possible_paths:
        logger.debug("Checking flag image at: %s (exists: %s)", flag_path, flag_path.exists())
        if flag_path.exists():
            logger.info("Found flag image for %s at: %s", language_code, flag_path)
            return flag_path
    
    logger.warning("Flag image not found for %s in any of the checked paths", language_code)
    return None


def apply_rounded_corners(image: Image.Image, corner_radius_px: int) -> Image.Image:
    """
    Apply rounded corners to a PIL Image using a mask.
    
    Args:
        image: PIL Image to apply rounded corners to
        corner_radius_px: Corner radius in pixels
    
    Returns:
        PIL Image with rounded corners applied (RGBA mode)
    """
    # Convert to RGBA to support transparency for rounded corners
    if image.mode != "RGBA":
        image = image.convert("RGBA")
    
    # Ensure reasonable radius
    corner_radius_px = max(1, min(corner_radius_px, min(image.size) // 2))
    
    # Create mask for rounded corners
    width, height = image.size
    mask = Image.new("L", (width, height), 0)
    draw = ImageDraw.Draw(mask)
    
    # Draw rounded rectangle - try the modern method first
    try:
        # PIL 9.0.0+ has rounded_rectangle
        if hasattr(draw, 'rounded_rectangle'):
            draw.rounded_rectangle(
                [(0, 0), (width - 1, height - 1)],
                radius=corner_radius_px,
                fill=255
            )
        else:
            raise AttributeError("rounded_rectangle not available")
    except (AttributeError, TypeError):
        # Fallback: create rounded rectangle manually
        # Fill main rectangle (excluding corners)
        draw.rectangle(
            [corner_radius_px, 0, width - corner_radius_px, height],
            fill=255
        )
        draw.rectangle(
            [0, corner_radius_px, width, height - corner_radius_px],
            fill=255
        )
        # Draw corner circles
        for x, y in [
            (corner_radius_px, corner_radius_px),  # top-left
            (width - corner_radius_px, corner_radius_px),  # top-right
            (corner_radius_px, height - corner_radius_px),  # bottom-left
            (width - corner_radius_px, height - corner_radius_px)  # bottom-right
        ]:
            draw.ellipse(
                [x - corner_radius_px, y - corner_radius_px,
                 x + corner_radius_px, y + corner_radius_px],
                fill=255
            )
    
    # Apply mask to image alpha channel
    image.putalpha(mask)
    
    return image

