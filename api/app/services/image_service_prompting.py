"""Prompt and geometric image helpers for image_service."""

from typing import Optional

from PIL import Image as PILImage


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


def build_image_prompt(
    term: str,
    description: Optional[str] = None,
    topic_description: Optional[str] = None,
) -> str:
    """Build the prompt for concept image generation."""
    prompt = (
        "Create a sharp, highly detailed realistic square photograph in the context of a language learning app. "
        "Use crisp focus and clean edges; convey the meaning of this term as clearly as possible.\n\n"
    )
    prompt += f"Term or phrase: {term}\n"

    if description:
        prompt += f"Use this meaning: {description}\n"

    if topic_description:
        prompt += f"\nConsider following context when illustrating the phrase above: {topic_description}"

    prompt += (
        "IMPORTANT: The image must contain NO TEXT, NO WORDS, NO LETTERS, NO WRITING, NO LABELS, "
        "and NO WRITTEN SYMBOLS of any kind. The illustration should be purely visual and convey "
        "meaning through imagery only.\n\n"
    )
    prompt += (
        "Composition requirement: make this a full-bleed photo that reaches all four edges of the frame. "
        "Do not add any border, frame, outline, margin, matte, vignette edge, white edge, black edge, colored edge, "
        "letterboxing, or pillarboxing. The subject/background must extend to the very edge on every side.\n\n"
    )
    prompt += "Make it realistic looking.\n\n"
    return prompt
