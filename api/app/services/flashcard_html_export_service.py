"""
Flashcard export service.
Uses HTML/CSS (Jinja2 template) as the single source of styling.
PDF: headless Chromium print-to-PDF (vector text, sharp at any zoom). Falls back
to WeasyPrint or HTML if Playwright is unavailable.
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
from app.services.image_service import get_concept_image_url

logger = logging.getLogger(__name__)

# Optional Playwright for print-to-PDF (primary); WeasyPrint as fallback.
_playwright_available: Optional[bool] = None
_weasyprint_available: Optional[bool] = None


def _playwright_ok() -> bool:
    global _playwright_available
    if _playwright_available is not None:
        return _playwright_available
    try:
        from playwright.async_api import async_playwright  # noqa: F401
        _playwright_available = True
    except Exception as e:
        logger.info("Playwright not available (print-to-PDF will be skipped): %s", e)
        _playwright_available = False
    return _playwright_available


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
        concept_image_url = get_concept_image_url(concept.id)
        if concept_image_url:
            img_data = download_image(concept_image_url)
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


def render_flashcards_html(
    sides: List[Dict[str, Any]],
    for_screenshot: bool = False,
) -> str:
    """Render card sides to HTML using the Jinja2 template (single source of styling).
    When for_screenshot is False, uses @page and mm dimensions for print/PDF."""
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
        for_screenshot=for_screenshot,
    )


async def _html_to_pdf_print(sides: List[Dict[str, Any]]) -> Optional[bytes]:
    """
    Render all cards in a headless browser and print to PDF (vector text, sharp at any zoom).
    Uses CSS @page (74mm x 105mm) and page-break-after so each card is one PDF page.
    Returns None on failure. Requires Chromium: `playwright install chromium` (e.g. in Docker).
    """
    if not _playwright_ok():
        return None
    try:
        from playwright.async_api import async_playwright
    except ImportError as e:
        logger.info("Playwright not available for print-to-PDF: %s", e)
        return None

    html_string = render_flashcards_html(sides, for_screenshot=False)

    try:
        async with async_playwright() as p:
            browser = await p.chromium.launch(headless=True)
            try:
                context = await browser.new_context()
                page = await context.new_page()
                await page.set_content(html_string, wait_until="load")
                await page.emulate_media(media="print")
                await page.wait_for_timeout(200)

                pdf_bytes = await page.pdf(
                    prefer_css_page_size=True,
                    print_background=True,
                )
                return pdf_bytes
            finally:
                await browser.close()
    except Exception as e:
        logger.warning("Playwright print-to-PDF failed, trying other export: %s", e)
        return None


def _html_to_pdf_weasyprint(html_string: str) -> Optional[bytes]:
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
        logger.warning("WeasyPrint HTML->PDF failed: %s", e)
        return None


async def export_flashcards(sides: List[Dict[str, Any]]) -> Tuple[bytes, str, str]:
    """
    Export flashcards: try PDF via headless Chromium print-to-PDF (vector), then WeasyPrint, else HTML.
    Returns (body_bytes, media_type, filename). Async so Playwright runs in the asyncio loop.
    """
    if not sides:
        raise ValueError("sides cannot be empty")

    # 1) Headless Chromium print-to-PDF (vector text, sharp at any zoom)
    pdf_bytes = await _html_to_pdf_print(sides)
    if pdf_bytes is not None:
        return (pdf_bytes, "application/pdf", "flashcards.pdf")

    # 2) WeasyPrint HTML→PDF (may differ from browser rendering)
    html_string = render_flashcards_html(sides)
    pdf_bytes = _html_to_pdf_weasyprint(html_string)
    if pdf_bytes is not None:
        return (pdf_bytes, "application/pdf", "flashcards.pdf")

    # 3) Return HTML
    return (html_string.encode("utf-8"), "text/html; charset=utf-8", "flashcards.html")
