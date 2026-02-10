"""
Flashcard export service.
Uses HTML/CSS (Jinja2 template) as the single source of styling.
Tries to convert HTML to PDF with WeasyPrint when available; otherwise returns HTML.
"""
import base64
import logging
from io import BytesIO
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from jinja2 import Environment, FileSystemLoader

from app.models.models import Concept, Lemma
from app.services.flashcard_service import (
    decode_html_entities,
    download_image,
    get_language_flag_image_path,
    process_arabic_text,
    should_use_unicode_font,
)

logger = logging.getLogger(__name__)

# Optional WeasyPrint for HTML->PDF (requires system libs: Pango, GObject).
# If not available, we export HTML instead.
_weasyprint_available: Optional[bool] = None


def _weasyprint_ok() -> bool:
    global _weasyprint_available
    if _weasyprint_available is not None:
        return _weasyprint_available
    try:
        from weasyprint import CSS, HTML  # noqa: F401
        _weasyprint_available = True
    except Exception as e:
        logger.info("WeasyPrint not available (PDF export will fall back to HTML): %s", e)
        _weasyprint_available = False
    return _weasyprint_available


def _template_dir() -> Path:
    return Path(__file__).resolve().parent.parent / "templates" / "flashcards"


def _assets_fonts_dir() -> Path:
    return Path(__file__).resolve().parent.parent.parent / "assets" / "fonts" / "tt_ramillas"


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


def _encode_image_to_base64(image_bytes: BytesIO) -> str:
    image_bytes.seek(0)
    return base64.b64encode(image_bytes.read()).decode("ascii")


def build_sides(
    concepts: List[Tuple[Concept, List[Lemma]]],
    language_front: str,
    language_back: str,
) -> List[Dict[str, Any]]:
    """
    Build a list of card sides (front, back, front, back, ...).
    Each side has: flag_base64, image_base64, phrase, ipa, description, language_code.
    """
    sides: List[Dict[str, Any]] = []
    for concept, lemmas in concepts:
        lemma_front = next(
            (l for l in lemmas if l.language_code.lower() == language_front.lower()),
            None,
        )
        lemma_back = next(
            (l for l in lemmas if l.language_code.lower() == language_back.lower()),
            None,
        )
        if not lemma_front or not lemma_back:
            logger.warning(
                "Concept %d missing lemma for front=%s or back=%s, skipping",
                concept.id,
                language_front,
                language_back,
            )
            continue

        image_base64: Optional[str] = None
        if concept.image_url:
            img_data = download_image(concept.image_url)
            if img_data:
                image_base64 = _encode_image_to_base64(img_data)

        for lemma, lang_code in [(lemma_front, language_front), (lemma_back, language_back)]:
            phrase = decode_html_entities(lemma.term or "")
            if should_use_unicode_font(lang_code, phrase):
                phrase = process_arabic_text(phrase)
            ipa_raw = (lemma.ipa or "").strip()
            ipa = decode_html_entities(ipa_raw) if ipa_raw else None
            desc_raw = (lemma.description or "").strip()
            description = decode_html_entities(desc_raw) if desc_raw else None
            if description and should_use_unicode_font(lang_code, description):
                description = process_arabic_text(description)

            flag_base64: Optional[str] = None
            flag_path = get_language_flag_image_path(lang_code)
            if flag_path and flag_path.exists():
                try:
                    with open(flag_path, "rb") as f:
                        flag_base64 = base64.b64encode(f.read()).decode("ascii")
                except OSError as e:
                    logger.warning("Failed to read flag for %s: %s", lang_code, e)

            attribution = (concept.attribution or "").strip() or None
            caption_date = (
                concept.photo_created_at.strftime("%d-%m-%Y")
                if concept.photo_created_at
                else None
            )
            sides.append(
                {
                    "flag_base64": flag_base64,
                    "image_base64": image_base64,
                    "phrase": phrase or "",
                    "ipa": ipa,
                    "description": description or "",
                    "language_code": lang_code,
                    "attribution": attribution,
                    "caption_date": caption_date,
                }
            )
    return sides


def render_flashcards_html(sides: List[Dict[str, Any]]) -> str:
    """Render card sides to HTML using the Jinja2 template (single source of styling)."""
    if not sides:
        raise ValueError("sides cannot be empty")
    font_medium = _load_font_base64("TT Ramillas Trial Medium.ttf")
    font_bold = _load_font_base64("TT Ramillas Trial Bold.ttf")
    env = Environment(loader=FileSystemLoader(str(_template_dir())))
    template = env.get_template("card.html")
    return template.render(
        sides=sides,
        font_ramillas_medium_base64=font_medium or "",
        font_ramillas_bold_base64=font_bold or "",
    )


def _html_to_pdf(html_string: str) -> Optional[bytes]:
    """Convert HTML to PDF with WeasyPrint if available. Returns None on failure."""
    if not _weasyprint_ok():
        return None
    try:
        from weasyprint import CSS, HTML
        a7_css = "@page { size: 74mm 105mm; margin: 4mm; }"
        doc = HTML(string=html_string)
        pdf_bytes = doc.write_pdf(stylesheets=[CSS(string=a7_css)])
        return pdf_bytes
    except Exception as e:
        logger.warning("WeasyPrint HTML->PDF failed, falling back to HTML export: %s", e)
        return None


def export_flashcards(sides: List[Dict[str, Any]]) -> Tuple[bytes, str, str]:
    """
    Export flashcards: try PDF (WeasyPrint), else return HTML.
    Returns (body_bytes, media_type, filename).
    """
    if not sides:
        raise ValueError("sides cannot be empty")
    html_string = render_flashcards_html(sides)
    pdf_bytes = _html_to_pdf(html_string)
    if pdf_bytes is not None:
        return (pdf_bytes, "application/pdf", "flashcards.pdf")
    return (html_string.encode("utf-8"), "text/html; charset=utf-8", "flashcards.html")
