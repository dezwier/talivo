"""HTML to PDF for the flashcard export: headless Chromium (vector text), else WeasyPrint."""
import io
import logging
from typing import Iterable, List, Optional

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


# Paints each card photo, cropped to its box and faded into the card's glow (the field
# _card_field.html painted; white where there is none), into plain JPEG pixels (300 dpi).
# PDF viewers draw a see-through gradient layer unevenly (a hard line, or no fade at
# all); a flat image looks the same everywhere.
_BAKE_PHOTO_FADE_JS = """
async () => {
  const scale = 300 / 96;
  for (const box of document.querySelectorAll('.card-photo')) {
    const img = box.querySelector('img.card-image');
    if (!img) continue;
    try { await img.decode(); } catch (e) { continue; }
    const w = box.clientWidth, h = box.clientHeight;
    if (!w || !h || !img.naturalWidth) continue;
    const c = document.createElement('canvas');
    c.width = Math.round(w * scale);
    c.height = Math.round(h * scale);
    const card = box.closest('.card');
    const field = card && card._talivoField;
    // With a field, the photo is drawn on a layer of its own and faded out to show the
    // field under it; without one, it is faded into white.
    const layer = field ? document.createElement('canvas') : c;
    layer.width = c.width;
    layer.height = c.height;
    const ctx = layer.getContext('2d');
    ctx.imageSmoothingQuality = 'high';
    const f = Math.max(c.width / img.naturalWidth, c.height / img.naturalHeight);
    const dw = img.naturalWidth * f, dh = img.naturalHeight * f;
    ctx.drawImage(img, (c.width - dw) / 2, (c.height - dh) / 2, dw, dh);
    // Portrait: the photo fades into the text below it. Landscape (.ls): into the text
    // beside it, on its right, or on its left on a back (.ls--mirror).
    const cell = box.closest('.ls');
    let g;
    if (!cell) {
      const fh = c.height * 0.26, y0 = c.height - fh;
      g = ctx.createLinearGradient(0, y0, 0, c.height);
    } else if (cell.classList.contains('ls--mirror')) {
      g = ctx.createLinearGradient(c.width * 0.24, 0, 0, 0);
    } else {
      g = ctx.createLinearGradient(c.width * 0.76, 0, c.width, 0);
    }
    for (let i = 0; i <= 10; i++) {
      const t = i / 10;
      g.addColorStop(t, `rgba(255,255,255,${(t * t * (3 - 2 * t)).toFixed(3)})`);
    }
    if (field) ctx.globalCompositeOperation = 'destination-out';
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, c.width, c.height);
    if (field) {
      // The field under the photo's box (layout sizes: an A4 card may be drawn scaled).
      const k = field.width / card.clientWidth;
      const out = c.getContext('2d');
      out.imageSmoothingQuality = 'high';
      out.drawImage(field, box.offsetLeft * k, box.offsetTop * k, w * k, h * k, 0, 0, c.width, c.height);
      out.drawImage(layer, 0, 0);
    }
    img.src = c.toDataURL('image/jpeg', 0.9);
    try { await img.decode(); } catch (e) {}
    box.classList.add('card-photo--baked');
  }
}
"""

# Paints the cards' glow (_card_field.html) at the photos' final size, before the bake.
_PAINT_FIELDS_JS = """
async () => {
  await document.fonts.ready;
  if (window.talivoPaintFields) await window.talivoPaintFields();
}
"""

# Runs the landscape fit the page defines (_landscape_fit.html) once its fonts are loaded.
_FIT_LANDSCAPE_JS = """
async () => {
  await document.fonts.ready;
  if (window.talivoFitLandscape) window.talivoFitLandscape();
}
"""


_MM = 72 / 25.4

# Finished page sizes (mm) and the bleed around the cut line.
A7_PAGE_MM = (80.0, 111.0)  # A7 (74×105) plus 3 mm bleed on every side
A7_LANDSCAPE_PAGE_MM = (111.0, 80.0)  # the same card on its side
A7_BLEED_MM = 3.0
A4_PAGE_MM = (297.0, 210.0)  # A4 landscape: 4×2 portrait cards
A4_PORTRAIT_PAGE_MM = (210.0, 297.0)  # A4 upright: 2×4 landscape cards


def fit_and_merge_pdfs(pdfs: Iterable[bytes], page_mm: tuple, bleed_mm: float = 0.0) -> bytes:
    """One PDF of all pages of ``pdfs``, each page exactly ``page_mm`` with a TrimBox
    ``bleed_mm`` inside it.

    Chromium rounds an @page size up to its own units (80×111 mm comes out 0.1×0.17 mm
    larger) and lays the card out a hair narrower: an unpainted strip, white in print,
    runs along the right and bottom edge of every card. The card is drawn from the top
    left, so cutting each page box to the exact size from there removes it. Print shops
    read the TrimBox (the cut line) and BleedBox (the paper the photo may run onto).
    """
    from pypdf import PdfReader, PdfWriter
    from pypdf.generic import RectangleObject

    width, height = page_mm[0] * _MM, page_mm[1] * _MM
    bleed = bleed_mm * _MM
    writer = PdfWriter()
    for pdf_bytes in pdfs:
        for page in PdfReader(io.BytesIO(pdf_bytes)).pages:
            left = float(page.mediabox.left)
            top = float(page.mediabox.top)
            box = RectangleObject([left, top - height, left + width, top])
            page.mediabox = box
            page.cropbox = box
            page.bleedbox = box
            page.trimbox = RectangleObject(
                [left + bleed, top - height + bleed, left + width - bleed, top - bleed]
            )
            writer.add_page(page)
    out = io.BytesIO()
    writer.write(out)
    return out.getvalue()


def fit_pdf_pages(pdf_bytes: bytes, page_mm: tuple, bleed_mm: float = 0.0) -> bytes:
    """``fit_and_merge_pdfs`` for one PDF."""
    return fit_and_merge_pdfs([pdf_bytes], page_mm, bleed_mm)


async def _print_page(browser, html_string: str) -> bytes:
    context = await browser.new_context()
    try:
        page = await context.new_page()
        await page.set_content(html_string, wait_until="load")
        await page.emulate_media(media="print")
        # Landscape cards size their photo to their text: with the print fonts in, before
        # the fades are baked to the photo's final width.
        await page.evaluate(_FIT_LANDSCAPE_JS)
        await page.evaluate(_PAINT_FIELDS_JS)
        await page.evaluate(_BAKE_PHOTO_FADE_JS)
        await page.wait_for_timeout(200)
        return await page.pdf(prefer_css_page_size=True, print_background=True)
    finally:
        await context.close()


async def html_to_pdf_chromium(html_string: str) -> Optional[bytes]:
    """Run Playwright print-to-PDF on the given HTML. Page size comes from CSS @page in the HTML."""
    if not _playwright_ok():
        return None
    try:
        from playwright.async_api import async_playwright
    except ImportError as e:
        logger.info("Playwright not available for print-to-PDF: %s", e)
        return None
    try:
        async with async_playwright() as p:
            browser = await p.chromium.launch(headless=True)
            try:
                return await _print_page(browser, html_string)
            finally:
                await browser.close()
    except Exception as e:
        logger.warning("Playwright print-to-PDF failed, trying other export: %s", e)
        return None


async def html_chunks_to_pdf_chromium(html_chunks: Iterable[str]) -> List[bytes]:
    """Print each HTML document in one shared browser, one PDF each (a large export in parts,
    so no single page holds a thousand photos). Raises when Chromium is unavailable or fails."""
    from playwright.async_api import async_playwright

    out: List[bytes] = []
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        try:
            for html_string in html_chunks:
                out.append(await _print_page(browser, html_string))
        finally:
            await browser.close()
    return out


def html_to_pdf_weasyprint(
    html_string: str, page_size_a4: bool = False, landscape: bool = False
) -> Optional[bytes]:
    """Convert HTML to PDF with WeasyPrint if available. Returns None on failure.
    When page_size_a4 is True, use A4 landscape; otherwise A7 plus 3mm bleed (80mm×111mm).
    Landscape cards turn both: A4 portrait, A7 111mm×80mm."""
    if not _weasyprint_ok():
        return None
    try:
        from weasyprint import CSS, HTML
        if page_size_a4:
            page_css = f"@page {{ size: A4 {'portrait' if landscape else 'landscape'}; margin: 0; }}"
        else:
            page_css = f"@page {{ size: {'111mm 80mm' if landscape else '80mm 111mm'}; margin: 0; }}"
        doc = HTML(string=html_string)
        pdf_bytes = doc.write_pdf(stylesheets=[CSS(string=page_css)])
        return pdf_bytes
    except Exception as e:
        logger.warning("WeasyPrint HTML->PDF failed: %s", e)
        return None
