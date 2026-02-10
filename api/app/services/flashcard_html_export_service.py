"""
Flashcard export service.
Uses HTML/CSS (Jinja2 template) as the single source of styling.
PDF: renders each A7 card in a headless browser, screenshots it, and assembles
images into an A7 PDF (preserves exact look of HTML). Falls back to WeasyPrint
or HTML if screenshot path is unavailable.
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

# A7 at 96 DPI (CSS pixels) for viewport
# 74mm = 74/25.4*96 ≈ 280 px, 105mm ≈ 397 px
A7_VIEWPORT_WIDTH = 280
A7_VIEWPORT_HEIGHT = 397
# 150 DPI for smaller PDFs (was 300); increase to 300/96 for print-quality
A7_DEVICE_SCALE = 300 / 96
# JPEG quality for card screenshots (smaller than PNG; 85–92 is a good range)
SCREENSHOT_JPEG_QUALITY = 92

# Optional Playwright for screenshot-based PDF (primary); WeasyPrint as fallback.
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
        logger.info("Playwright not available (screenshot PDF will be skipped): %s", e)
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


def _crop_screenshot_border(
    image_bytes: bytes, pixels: int = 3, as_jpeg: bool = False, jpeg_quality: int = 88
) -> bytes:
    """Crop `pixels` off each side. Returns PNG or JPEG bytes (JPEG for smaller PDF)."""
    from PIL import Image
    img = Image.open(BytesIO(image_bytes))
    if img.mode in ("RGBA", "P"):
        img = img.convert("RGB")
    w, h = img.size
    if w <= 2 * pixels or h <= 2 * pixels:
        if as_jpeg:
            out = BytesIO()
            img.save(out, format="JPEG", quality=jpeg_quality, optimize=True)
            return out.getvalue()
        out = BytesIO()
        img.save(out, format="PNG")
        return out.getvalue()
    cropped = img.crop((pixels, pixels, w - pixels, h - pixels))
    out = BytesIO()
    if as_jpeg:
        cropped.save(out, format="JPEG", quality=jpeg_quality, optimize=True)
    else:
        cropped.save(out, format="PNG")
    return out.getvalue()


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


def render_flashcards_html(
    sides: List[Dict[str, Any]],
    for_screenshot: bool = False,
) -> str:
    """Render card sides to HTML using the Jinja2 template (single source of styling).
    When for_screenshot is True, card dimensions are in px (874×1240) for pixel-exact capture."""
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


async def _html_to_pdf_screenshot(sides: List[Dict[str, Any]]) -> Optional[bytes]:
    """
    Render each A7 card in a headless browser, screenshot it, and build an A7 PDF.
    Preserves the exact appearance of the HTML (fonts, layout, images). Returns None on failure.
    Uses Playwright async API so it is safe to call from FastAPI's asyncio loop.
    Requires Chromium: run `playwright install chromium` after pip install (e.g. in Docker).
    """
    if not _playwright_ok():
        return None
    try:
        import img2pdf
        from playwright.async_api import async_playwright
    except ImportError as e:
        logger.info("Screenshot PDF dependencies missing: %s", e)
        return None

    html_string = render_flashcards_html(sides, for_screenshot=True)
    image_bytes_list: List[BytesIO] = []
    jpeg_quality = SCREENSHOT_JPEG_QUALITY

    try:
        async with async_playwright() as p:
            browser = await p.chromium.launch(headless=True)
            try:
                # Viewport = A7 in CSS px; device_scale_factor gives final DPI (150 for smaller PDF)
                context = await browser.new_context(
                    viewport={
                        "width": A7_VIEWPORT_WIDTH,
                        "height": A7_VIEWPORT_HEIGHT,
                    },
                    device_scale_factor=A7_DEVICE_SCALE,
                )
                page = await context.new_page()
                await page.set_content(html_string, wait_until="networkidle")
                await page.wait_for_timeout(300)

                cards = page.locator(".card-page")
                n = await cards.count()
                for i in range(n):
                    card = cards.nth(i)
                    # JPEG screenshots are much smaller than PNG; img2pdf embeds them as-is
                    shot_bytes = await card.screenshot(type="jpeg", quality=jpeg_quality)
                    cropped_bytes = _crop_screenshot_border(
                        shot_bytes, pixels=3, as_jpeg=True, jpeg_quality=jpeg_quality
                    )
                    image_bytes_list.append(BytesIO(cropped_bytes))
            finally:
                await browser.close()
    except Exception as e:
        logger.warning("Playwright screenshot failed, trying other export: %s", e)
        return None

    if not image_bytes_list:
        return None

    try:
        a7_pt = (img2pdf.mm_to_pt(74), img2pdf.mm_to_pt(105))
        layout = img2pdf.get_layout_fun(a7_pt)
        # img2pdf embeds JPEG/PNG as-is (no re-encode) for small PDF size
        pdf_bytes = img2pdf.convert(
            [bio.getvalue() for bio in image_bytes_list],
            layout_fun=layout,
        )
        return pdf_bytes
    except Exception as e:
        logger.warning("img2pdf failed: %s", e)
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
    Export flashcards: try PDF via screenshot (exact HTML look), then WeasyPrint, else HTML.
    Returns (body_bytes, media_type, filename). Async so Playwright runs in the asyncio loop.
    """
    if not sides:
        raise ValueError("sides cannot be empty")

    # 1) Screenshot each card in headless browser → images → A7 PDF (preserves exact appearance)
    pdf_bytes = await _html_to_pdf_screenshot(sides)
    if pdf_bytes is not None:
        return (pdf_bytes, "application/pdf", "flashcards.pdf")

    # 2) WeasyPrint HTML→PDF (may differ from browser rendering)
    html_string = render_flashcards_html(sides)
    pdf_bytes = _html_to_pdf_weasyprint(html_string)
    if pdf_bytes is not None:
        return (pdf_bytes, "application/pdf", "flashcards.pdf")

    # 3) Return HTML
    return (html_string.encode("utf-8"), "text/html; charset=utf-8", "flashcards.html")
