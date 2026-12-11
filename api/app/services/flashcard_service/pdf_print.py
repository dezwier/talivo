"""HTML to PDF for the flashcard export: headless Chromium (vector text), else WeasyPrint."""
import logging
from typing import Optional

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


# Paints each card photo, cropped to its box and with the white fade, into plain JPEG
# pixels (300 dpi). PDF viewers draw a see-through gradient layer unevenly (a hard
# line, or no fade at all); a flat image looks the same everywhere.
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
    const ctx = c.getContext('2d');
    ctx.imageSmoothingQuality = 'high';
    const f = Math.max(c.width / img.naturalWidth, c.height / img.naturalHeight);
    const dw = img.naturalWidth * f, dh = img.naturalHeight * f;
    ctx.drawImage(img, (c.width - dw) / 2, (c.height - dh) / 2, dw, dh);
    const fh = c.height * 0.26, y0 = c.height - fh;
    const g = ctx.createLinearGradient(0, y0, 0, c.height);
    for (let i = 0; i <= 10; i++) {
      const t = i / 10;
      g.addColorStop(t, `rgba(255,255,255,${(t * t * (3 - 2 * t)).toFixed(3)})`);
    }
    ctx.fillStyle = g;
    ctx.fillRect(0, y0, c.width, fh + 1);
    img.src = c.toDataURL('image/jpeg', 0.9);
    try { await img.decode(); } catch (e) {}
    box.classList.add('card-photo--baked');
  }
}
"""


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
                context = await browser.new_context()
                page = await context.new_page()
                await page.set_content(html_string, wait_until="load")
                await page.emulate_media(media="print")
                await page.evaluate(_BAKE_PHOTO_FADE_JS)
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


def html_to_pdf_weasyprint(html_string: str, page_size_a4: bool = False) -> Optional[bytes]:
    """Convert HTML to PDF with WeasyPrint if available. Returns None on failure.
    When page_size_a4 is True, use A4 landscape; otherwise A7 plus 3mm bleed (80mm×111mm)."""
    if not _weasyprint_ok():
        return None
    try:
        from weasyprint import CSS, HTML
        if page_size_a4:
            page_css = "@page { size: A4 landscape; margin: 0; }"
        else:
            page_css = "@page { size: 80mm 111mm; margin: 0; }"
        doc = HTML(string=html_string)
        pdf_bytes = doc.write_pdf(stylesheets=[CSS(string=page_css)])
        return pdf_bytes
    except Exception as e:
        logger.warning("WeasyPrint HTML->PDF failed: %s", e)
        return None
