"""
Flashcard export service.
Uses HTML/CSS (Jinja2 template) as the single source of styling.
PDF: headless Chromium print-to-PDF (vector text, sharp at any zoom). Falls back
to WeasyPrint or HTML if Playwright is unavailable.
"""
import base64
import logging
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from jinja2 import Environment, FileSystemLoader
from PIL import Image
from sqlmodel import Session

from app.models.models import Concept, Lemma
from app.services.flashcard_service.service import (
    decode_html_entities,
    download_image,
    get_language_flag_image_path,
    process_arabic_text,
    should_use_unicode_font,
)
from app.services.image_service.service import (
    concept_image_asset_path,
    get_concept_image_url,
    get_image_path_from_url,
)
from app.services.object_storage import get_object_bytes, object_storage_enabled
from app.services.lemma_service.script import (
    build_lemma_script_payloads,
    get_default_script_text_for_lemma,
)
from app.utils.ipa import normalize_ipa
from app.utils.lemma_word_display import lemma_ipa_and_word_metadata_line
from app.utils.tengwar_transcribe import transcribe_to_tengwar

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
    return Path(__file__).resolve().parent.parent.parent / "templates" / "flashcards"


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
    """Base64 of assets/fonts/<folder>/<filename>, or None. Noto Sans Mono: every IPA sign."""
    path = _assets_fonts_dir().parent / folder / filename
    if not path.exists():
        logger.debug("Font not found: %s", path)
        return None
    try:
        return base64.b64encode(path.read_bytes()).decode("ascii")
    except OSError as e:
        logger.warning("Could not read font %s: %s", path, e)
        return None


def _font_context() -> Dict[str, str]:
    """Embedded fonts shared by both page templates."""
    return {
        "font_ramillas_medium_base64": _load_font_base64("TT Ramillas Trial Medium.ttf") or "",
        "font_ramillas_bold_base64": _load_font_base64("TT Ramillas Trial Bold.ttf") or "",
        "font_tengwar_base64": _load_tengwar_font_base64() or "",
        "font_noto_sans_base64": _load_noto_sans_base64() or "",
        "font_inter_regular_base64": _load_inter_base64("Inter-Regular.ttf") or "",
        "font_noto_mono_base64": _load_font_file_base64("noto_sans_mono", "NotoSansMono-Regular.ttf") or "",
        "font_inter_italic_base64": _load_inter_base64("Inter-Italic.ttf") or "",
    }


def _example_sentence(lemma: Lemma) -> Optional[str]:
    """Example sentence of a word lemma (lemma_word.example_sentence), as on the app card."""
    word = getattr(lemma, "word_features", None)
    raw = (getattr(word, "example_sentence", None) or "").strip() if word else ""
    return decode_html_entities(raw) if raw else None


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


# A card photo is at most 80 mm wide (A7 plus bleed): 1000 px is over 300 dpi.
_PRINT_IMAGE_MAX_PX = 1000
_IMAGE_FETCH_WORKERS = 8


def _concept_image_bytes(concept: Concept) -> Optional[bytes]:
    """Photo bytes straight from the bucket or the volume; over HTTP only from a public origin.

    Never ask this API for its own /assets: the export would wait on itself.
    """
    asset_path = concept_image_asset_path(concept.id)
    if object_storage_enabled():
        try:
            data = get_object_bytes(asset_path)
            if data:
                return data
        except Exception as e:
            logger.warning("Bucket read failed for %s: %s", asset_path, e)
    else:
        local = get_image_path_from_url(asset_path)
        if local is not None and local.is_file():
            return local.read_bytes()
    url = get_concept_image_url(concept.id, version=concept.image_mtime)
    if url and url.startswith(("http://", "https://")):
        img = download_image(url)
        if img is not None:
            return img.getvalue()
    return None


def _print_image_base64(data: bytes) -> Optional[str]:
    """Downscale to print size and re-encode as JPEG, so the PDF stays small and renders fast."""
    try:
        with Image.open(BytesIO(data)) as im:
            im = im.convert("RGB")
            im.thumbnail((_PRINT_IMAGE_MAX_PX, _PRINT_IMAGE_MAX_PX), Image.LANCZOS)
            out = BytesIO()
            im.save(out, format="JPEG", quality=85, optimize=True)
            return base64.b64encode(out.getvalue()).decode("ascii")
    except Exception as e:
        logger.warning("Could not prepare card image: %s", e)
        return None


def _load_concept_images(concepts: List[Tuple[Concept, List[Lemma]]]) -> Dict[int, str]:
    """Concept id -> base64 JPEG for every concept with a photo, fetched in parallel."""

    def one(concept: Concept) -> Tuple[int, Optional[str]]:
        data = _concept_image_bytes(concept)
        return concept.id, _print_image_base64(data) if data else None

    with ThreadPoolExecutor(max_workers=_IMAGE_FETCH_WORKERS) as pool:
        results = pool.map(one, [c for c, _ in concepts])
    return {cid: b64 for cid, b64 in results if b64}


def _learning_front_phrase_from_scripts(
    session: Session,
    lemma: Lemma,
    learning_script_codes: Optional[List[str]],
) -> Optional[str]:
    """Match app card: join script lines with '  ·  ', optional filter by script codes."""
    if lemma.id is None:
        return None
    payloads_by_id = build_lemma_script_payloads(session, [lemma.id])
    rows: List[Dict[str, Any]] = [
        r for r in payloads_by_id.get(lemma.id, []) if str(r.get("text") or "").strip()
    ]
    if not rows:
        return None
    if learning_script_codes:
        allow = {str(c).strip().lower() for c in learning_script_codes if str(c).strip()}
        rows = [
            r
            for r in rows
            if str(r.get("script_code") or "").strip().lower() in allow
        ]
    if not rows:
        return None

    def _sort_key(r: Dict[str, Any]) -> Tuple[bool, int]:
        is_def = bool(r.get("is_default"))
        lo = int(r.get("learning_order") or 0)
        # Default script first (matches LanguageLemmaWidget sort)
        return (not is_def, lo)

    rows.sort(key=_sort_key)
    texts: List[str] = []
    for r in rows:
        t = str(r.get("text") or "").strip()
        if t:
            texts.append(decode_html_entities(t))
    if not texts:
        return None
    primary = texts[0]
    secondaries = [t for t in texts[1:] if t != primary]
    sep = "  ·  "
    if not secondaries:
        return primary
    return sep.join([primary] + secondaries)


def build_sides(
    session: Session,
    concepts: List[Tuple[Concept, List[Lemma]]],
    language_front: str,
    language_back: str,
    learning_script_codes: Optional[List[str]] = None,
) -> List[Dict[str, Any]]:
    """
    Build a list of card sides (front, back, front, back, ...).
    Each side has: flag_base64, image_base64, phrase, ipa, ipa_metadata_line,
    description, example_sentence, language_code.
    """
    sides: List[Dict[str, Any]] = []
    language_caps_cache: Dict[str, Tuple[bool, bool]] = {}
    images = _load_concept_images(concepts)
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

        image_base64 = images.get(concept.id)

        for lemma, lang_code in [(lemma_front, language_front), (lemma_back, language_back)]:
            if lang_code.lower() == language_front.lower():
                script_phrase = _learning_front_phrase_from_scripts(
                    session, lemma, learning_script_codes
                )
                if script_phrase:
                    phrase = script_phrase
                else:
                    default_text = (
                        get_default_script_text_for_lemma(session, lemma.id)
                        if lemma.id is not None
                        else None
                    )
                    phrase = decode_html_entities(default_text or "")
            else:
                default_text = (
                    get_default_script_text_for_lemma(session, lemma.id)
                    if lemma.id is not None
                    else None
                )
                phrase = decode_html_entities(default_text or "")
            if should_use_unicode_font(lang_code, phrase):
                phrase = process_arabic_text(phrase)
            ipa = normalize_ipa(decode_html_entities(lemma.ipa) if lemma.ipa else None)
            ipa_metadata_line = lemma_ipa_and_word_metadata_line(
                lemma,
                session,
                language_caps_cache=language_caps_cache,
            )
            desc_raw = (lemma.description or "").strip()
            description = decode_html_entities(desc_raw) if desc_raw else None
            if description and should_use_unicode_font(lang_code, description):
                description = process_arabic_text(description)
            example_sentence = _example_sentence(lemma)
            if example_sentence and should_use_unicode_font(lang_code, example_sentence):
                example_sentence = process_arabic_text(example_sentence)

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
            side_data: Dict[str, Any] = {
                "flag_base64": flag_base64,
                "image_base64": image_base64,
                "phrase": phrase or "",
                "ipa": ipa,
                "ipa_metadata_line": ipa_metadata_line,
                "description": description or "",
                "example_sentence": example_sentence or "",
                "language_code": lang_code,
                "attribution": attribution,
                "caption_date": caption_date,
            }
            if lang_code.lower() == "ev":
                side_data["phrase_tengwar"] = transcribe_to_tengwar(phrase)
                side_data["description_tengwar"] = transcribe_to_tengwar(
                    lemma.description or ""
                )
                if example_sentence:
                    side_data["example_tengwar"] = transcribe_to_tengwar(example_sentence)
            sides.append(side_data)
    return sides


def _title_card_grid_for_card_count(num_cards: int) -> Tuple[int, int]:
    """Return (cols, rows) for title card grid: 4×6 if 24+, 3×4 if 12+, 2×3 if 6+. Otherwise (0, 0)."""
    if num_cards >= 24:
        return (4, 6)
    if num_cards >= 12:
        return (3, 4)
    if num_cards >= 6:
        return (2, 3)
    return (0, 0)


def build_title_card_data(
    sides: List[Dict[str, Any]],
    include_title_card: bool = True,
) -> Optional[Dict[str, Any]]:
    """
    Build data for the title card when include_title_card is True and there are at least 6 cards.
    Grid size: 4×6 (24+ cards), 3×4 (12+), 2×3 (6+). Returns None otherwise.
    """
    if not include_title_card:
        return None
    num_cards = len(sides) // 2
    cols, rows = _title_card_grid_for_card_count(num_cards)
    if cols == 0:
        return None
    max_images = cols * rows
    front_sides = sides[0::2]
    images: List[str] = []
    for side in front_sides:
        if len(images) >= max_images:
            break
        img = side.get("image_base64")
        if img:
            images.append(img)
    return {
        "is_title_card": True,
        "images": images,
        "grid_cols": cols,
        "grid_rows": rows,
    }


def render_flashcards_html(
    sides: List[Dict[str, Any]],
    for_screenshot: bool = False,
    title_card: Optional[Dict[str, Any]] = None,
) -> str:
    """Render card sides to HTML using the Jinja2 template (single source of styling).
    When for_screenshot is False, uses @page and mm dimensions for print/PDF.
    If title_card is provided, it is rendered as the first page (same card size)."""
    if not sides:
        raise ValueError("sides cannot be empty")
    env = Environment(loader=FileSystemLoader(str(_template_dir())))
    template = env.get_template("card.html")
    return template.render(
        sides=sides,
        **_font_context(),
        for_screenshot=for_screenshot,
        title_card=title_card,
    )


CARDS_PER_A4_SHEET = 8
A4_GRID_COLS = 4
A4_GRID_ROWS = 2


def _mirror_grid_rows_for_back_4x2_long_edge(batch: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Reorder batch so back sheet aligns when printed double-sided (long-edge flip).
    When flipped over the long edge, front top becomes back bottom and front bottom becomes back top.
    So back sheet row 0 (top) = backs of front row 1 (cards 4,5,6,7); back row 1 (bottom) = backs of front row 0 (0,1,2,3).
    Result: back order [4,5,6,7, 0,1,2,3] so front 1 aligns with back 1 after flip."""
    if len(batch) <= A4_GRID_COLS:
        return list(batch)
    return list(batch[A4_GRID_COLS : A4_GRID_COLS + A4_GRID_COLS]) + list(batch[0:A4_GRID_COLS])


def _chunk_sides_for_a4(
    sides: List[Dict[str, Any]],
    title_card: Optional[Dict[str, Any]] = None,
) -> List[Tuple[List[Dict[str, Any]], List[Dict[str, Any]]]]:
    """Split sides (front, back, front, back, ...) into batches of 8 fronts + 8 backs per sheet.
    If title_card is provided, it is placed as the first front; first back slot is empty.
    Backs are row-mirrored so that when the sheet is flipped over the long edge, each front aligns with its back."""
    fronts = sides[0::2]
    backs = sides[1::2]
    if title_card is not None:
        fronts = [title_card] + fronts
        backs = [{"is_title_card_back": True}] + backs  # single source: _title_card_back_content.html
    sheets: List[Tuple[List[Dict[str, Any]], List[Dict[str, Any]]]] = []
    for i in range(0, len(fronts), CARDS_PER_A4_SHEET):
        f_batch = fronts[i : i + CARDS_PER_A4_SHEET]
        b_batch = backs[i : i + CARDS_PER_A4_SHEET]
        while len(f_batch) < CARDS_PER_A4_SHEET:
            f_batch.append({})
        while len(b_batch) < CARDS_PER_A4_SHEET:
            b_batch.append({})
        b_mirrored = _mirror_grid_rows_for_back_4x2_long_edge(b_batch)
        sheets.append((f_batch, b_mirrored))
    return sheets


def render_flashcards_html_a4(
    sides: List[Dict[str, Any]],
    title_card: Optional[Dict[str, Any]] = None,
) -> str:
    """Render card sides as A4 sheets: 8 A7 fronts per page (4×2 landscape), then 8 backs for double-sided alignment.
    If title_card is provided, it is the first cell on the first sheet."""
    if not sides:
        raise ValueError("sides cannot be empty")
    sheets = _chunk_sides_for_a4(sides, title_card=title_card)
    env = Environment(loader=FileSystemLoader(str(_template_dir())))
    template = env.get_template("card_a4_sheet.html")
    return template.render(
        sheets=[{"fronts": f, "backs": b} for f, b in sheets],
        **_font_context(),
    )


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


async def _html_to_pdf_print_from_html(html_string: str) -> Optional[bytes]:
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


async def _html_to_pdf_print(
    sides: List[Dict[str, Any]],
    arrange_for_a4: bool = False,
    title_card: Optional[Dict[str, Any]] = None,
) -> Optional[bytes]:
    """
    Render all cards in a headless browser and print to PDF (vector text, sharp at any zoom).
    When arrange_for_a4 is False: CSS @page 80mm×111mm (A7 plus 3mm bleed), one card per page.
    When True: CSS @page A4 landscape, 8 A7 fronts then 8 backs per sheet.
    Returns None on failure. Requires Chromium: `playwright install chromium` (e.g. in Docker).
    """
    if arrange_for_a4:
        html_string = render_flashcards_html_a4(sides, title_card=title_card)
    else:
        html_string = render_flashcards_html(sides, for_screenshot=False, title_card=title_card)
    return await _html_to_pdf_print_from_html(html_string)


def _html_to_pdf_weasyprint(html_string: str, page_size_a4: bool = False) -> Optional[bytes]:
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


async def export_flashcards(
    sides: List[Dict[str, Any]],
    arrange_for_a4: bool = False,
    include_title_card: bool = False,
) -> Tuple[bytes, str, str]:
    """
    Export flashcards: try PDF via headless Chromium print-to-PDF (vector), then WeasyPrint, else HTML.
    When arrange_for_a4 is True, layout is 8 A7 cards per A4 sheet (4×2 landscape) and 8 backs on reverse (aligned).
    When include_title_card is True and there are 6+ cards, first card is a title card (grid 2×3, 3×4, or 4×6).
    Returns (body_bytes, media_type, filename). Async so Playwright runs in the asyncio loop.
    """
    if not sides:
        raise ValueError("sides cannot be empty")

    title_card = build_title_card_data(sides, include_title_card=include_title_card)

    if arrange_for_a4:
        html_string = render_flashcards_html_a4(sides, title_card=title_card)
    else:
        html_string = render_flashcards_html(sides, title_card=title_card)

    # 1) Headless Chromium print-to-PDF (vector text, sharp at any zoom)
    pdf_bytes = await _html_to_pdf_print(sides, arrange_for_a4=arrange_for_a4, title_card=title_card)
    if pdf_bytes is not None:
        logger.info("flashcard export backend=playwright")
        return (pdf_bytes, "application/pdf", "flashcards.pdf")

    # 2) WeasyPrint HTML→PDF (may differ from browser rendering)
    pdf_bytes = _html_to_pdf_weasyprint(html_string, page_size_a4=arrange_for_a4)
    if pdf_bytes is not None:
        logger.info("flashcard export backend=weasyprint")
        return (pdf_bytes, "application/pdf", "flashcards.pdf")

    # 3) Return HTML (production Railpack image has no Chromium / WeasyPrint)
    logger.info("flashcard export backend=html")
    return (html_string.encode("utf-8"), "text/html; charset=utf-8", "flashcards.html")
