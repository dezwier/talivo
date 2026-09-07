"""Prompt and geometric image helpers for image_service."""

from typing import Optional

from PIL import Image as PILImage

# Delimiter: static Imagen instructions first, variable term/meaning after (implicit-cache friendly).
_IMAGE_SOURCE_DELIM = "\n\n---\n\nSubject to illustrate:\n\n"

_IMAGE_STATIC_PREFIX = """Create a sharp, highly detailed realistic square photograph in the context of a language learning app. \
Use crisp focus and clean edges; convey the meaning of the term below as clearly as possible.

IMPORTANT: The image must contain NO TEXT, NO WORDS, NO LETTERS, NO WRITING, NO LABELS, \
and NO WRITTEN SYMBOLS of any kind. The illustration should be purely visual and convey \
meaning through imagery only.

IMPORTANT: Full-bleed only. Fill the entire square to the last pixel on every side. \
The image must contain NO BORDER, NO FRAME, NO MARGIN, NO MATTE, NO OUTLINE, \
NO WHITE BORDER, NO BLACK BORDER, NO COLORED BORDER, NO WHITE BAR, NO BLACK BAR, \
NO LETTERBOX, NO PILLARBOX, NO POLAROID EDGE, NO FILM REBATE, and NO EMPTY STRIP. \
Do not draw a picture inside a picture, and do not place the photo on a canvas, wall, table, or album page. \
Background and subject must continue to all four edges with zero padding.

Make it realistic looking. Edge-to-edge photograph, no borders."""


def crop_to_square_resize_cap(img: PILImage.Image, max_edge: int) -> PILImage.Image:
    """Center-crop to square, then resize so edge is at most ``max_edge``."""
    width, height = img.size
    crop_size = min(width, height)
    left = (width - crop_size) // 2
    top = (height - crop_size) // 2
    right = left + crop_size
    bottom = top + crop_size
    img = img.crop((left, top, right, bottom))
    out_edge = min(max_edge, crop_size)
    if out_edge < crop_size:
        img = img.resize((out_edge, out_edge), PILImage.Resampling.LANCZOS)
    return img


def crop_to_square_and_resize(img: PILImage.Image, target_size: int = 300) -> PILImage.Image:
    """Center-crop image to square and resize to ``target_size``."""
    width, height = img.size
    crop_size = min(width, height)
    left = (width - crop_size) // 2
    top = (height - crop_size) // 2
    right = left + crop_size
    bottom = top + crop_size
    img = img.crop((left, top, right, bottom))
    return img.resize((target_size, target_size), PILImage.Resampling.LANCZOS)


def build_image_static_user_prefix() -> str:
    """Stable Imagen prompt prefix (identical bytes for every concept image)."""
    return _IMAGE_STATIC_PREFIX


def build_image_dynamic_user_suffix(
    term: str,
    description: Optional[str] = None,
    topic_description: Optional[str] = None,
) -> str:
    """Variable tail: term/meaning/context (most specific fields last)."""
    parts: list[str] = []
    if topic_description and topic_description.strip():
        parts.append(
            f"Consider following context when illustrating the term below: {topic_description.strip()}"
        )
    if description and description.strip():
        parts.append(f"Use this meaning: {description.strip()}")
    parts.append(f"Term or phrase: {term.strip()}")
    return "\n\n".join(parts)


def build_image_prompt(
    term: str,
    description: Optional[str] = None,
    topic_description: Optional[str] = None,
) -> str:
    """Build the full Imagen user prompt (static prefix, then delimiter, then dynamic suffix)."""
    static_prefix = build_image_static_user_prefix()
    dynamic_suffix = build_image_dynamic_user_suffix(
        term,
        description=description,
        topic_description=topic_description,
    )
    return f"{static_prefix}{_IMAGE_SOURCE_DELIM}{dynamic_suffix}"
