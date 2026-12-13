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
from typing import Any, Callable, Dict, Iterator, List, Optional, Sequence, Tuple

from jinja2 import Environment, FileSystemLoader
from PIL import Image
from sqlmodel import Session, select

from app.models.models import Concept, Language, Lemma
from app.services.flashcard_service.card_meta import (
    card_meta_text,
    card_topics,
    topic_names_by_concept,
)
from app.services.flashcard_service.end_card import end_card_for
from app.services.flashcard_service.fonts import font_context
from app.services.flashcard_service.pdf_print import (
    A4_PAGE_MM,
    A4_PORTRAIT_PAGE_MM,
    A7_BLEED_MM,
    A7_LANDSCAPE_PAGE_MM,
    A7_PAGE_MM,
    fit_and_merge_pdfs,
    html_chunks_to_pdf_chromium,
    html_to_pdf_chromium,
    html_to_pdf_weasyprint,
)
from app.services.flashcard_service.service import (
    decode_html_entities,
    download_image,
    get_language_flag_image_path,
    process_arabic_text,
    should_use_unicode_font,
)
from app.services.flashcard_service.title_card import (
    MOSAIC_TILES,
    build_title_card_data,
)
from app.services.image_service.service import get_image_path_from_url
from app.services.image_service.versions import concept_image_asset_paths
from app.services.lemma_service.script import (
    build_lemma_script_payloads,
    get_default_script_text_for_lemma,
)
from app.services.object_storage import (
    get_object_bytes,
    object_storage_enabled,
    public_asset_url,
)
from app.utils.ipa import normalize_ipa
from app.utils.lemma_word_display import lemma_ipa_and_word_metadata_line
from app.utils.tengwar_transcribe import transcribe_to_tengwar

logger = logging.getLogger(__name__)

def _template_dir() -> Path:
    return Path(__file__).resolve().parent.parent.parent / "templates" / "flashcards"


def _example_sentence(lemma: Lemma) -> Optional[str]:
    """Example sentence of a word lemma (lemma_word.example_sentence), as on the app card."""
    word = getattr(lemma, "word_features", None)
    raw = (getattr(word, "example_sentence", None) or "").strip() if word else ""
    return decode_html_entities(raw) if raw else None


# A card photo is at most 80 mm wide (A7 plus bleed): 1000 px is over 300 dpi.
_PRINT_IMAGE_MAX_PX = 1000
_IMAGE_FETCH_WORKERS = 8


def _concept_image_bytes(asset_path: str) -> Optional[bytes]:
    """Photo bytes straight from the bucket or the volume; over HTTP only from a public origin.

    Never ask this API for its own /assets: the export would wait on itself.
    """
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
    url = public_asset_url(asset_path)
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


def _load_concept_images(
    concepts: List[Tuple[Concept, List[Lemma]]],
    asset_paths: Dict[int, str],
) -> Dict[int, str]:
    """Concept id -> base64 JPEG for every concept with a photo, fetched in parallel.

    ``asset_paths``: concept id -> the /assets path of the image version to print.
    """

    def one(concept: Concept) -> Tuple[int, Optional[str]]:
        path = asset_paths.get(concept.id)
        data = _concept_image_bytes(path) if path else None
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


def load_concepts(
    session: Session, concept_ids: Sequence[int]
) -> List[Tuple[Concept, List[Lemma]]]:
    """(concept, lemmas) for each id that exists, in the order asked; two queries."""
    ids = list(dict.fromkeys(int(i) for i in concept_ids))
    if not ids:
        return []
    found = {c.id: c for c in session.exec(select(Concept).where(Concept.id.in_(ids))).all()}
    lemmas: Dict[int, List[Lemma]] = {}
    for lemma in session.exec(select(Lemma).where(Lemma.concept_id.in_(list(found)))).all():
        lemmas.setdefault(lemma.concept_id, []).append(lemma)
    return [(found[i], lemmas.get(i, [])) for i in ids if i in found]


def attach_images(session: Session, sides: List[Dict[str, Any]]) -> None:
    """Fill ``image_base64`` of sides that have none yet (both sides of a card share it)."""
    want = sorted({s["concept_id"] for s in sides if s.get("concept_id") and not s.get("image_base64")})
    if not want:
        return
    concepts = [c for c in session.exec(select(Concept).where(Concept.id.in_(want))).all()]
    images = _load_concept_images(
        [(c, []) for c in concepts], concept_image_asset_paths(session, want)
    )
    for side in sides:
        if side.get("concept_id") in images and not side.get("image_base64"):
            side["image_base64"] = images[side["concept_id"]]


def drop_images(sides: List[Dict[str, Any]]) -> None:
    """Free the photos of sides already printed (a large export holds one part at a time)."""
    for side in sides:
        if side:
            side.pop("image_base64", None)


_flag_cache: Dict[str, Optional[str]] = {}


def _flag_base64(lang_code: str) -> Optional[str]:
    key = lang_code.lower()
    if key not in _flag_cache:
        flag_base64: Optional[str] = None
        flag_path = get_language_flag_image_path(lang_code)
        if flag_path and flag_path.exists():
            try:
                flag_base64 = base64.b64encode(flag_path.read_bytes()).decode("ascii")
            except OSError as e:
                logger.warning("Failed to read flag for %s: %s", lang_code, e)
        _flag_cache[key] = flag_base64
    return _flag_cache[key]


def build_sides(
    session: Session,
    concepts: List[Tuple[Concept, List[Lemma]]],
    language_front: str,
    language_back: str,
    learning_script_codes: Optional[List[str]] = None,
    *,
    with_images: bool = True,
    on_concept: Optional[Callable[[int], None]] = None,
) -> List[Dict[str, Any]]:
    """
    Build a list of card sides (front, back, front, back, ...).
    Each side has: concept_id, flag_base64, image_base64, phrase, ipa, ipa_metadata_line,
    description, example_sentence, language_code, topics, meta_text.

    ``with_images=False`` leaves the photos out (``attach_images`` adds them later, a part
    at a time); ``on_concept(n)`` is called after each of the n concepts.
    """
    sides: List[Dict[str, Any]] = []
    language_caps_cache: Dict[str, Tuple[bool, bool]] = {}
    # The newest image version per concept (the admin's model list); one query.
    images = (
        _load_concept_images(
            concepts, concept_image_asset_paths(session, [c.id for c, _ in concepts])
        )
        if with_images
        else {}
    )
    topic_names = topic_names_by_concept(session, [c.id for c, _ in concepts])
    language_names = {
        code: (lang.name if (lang := session.get(Language, code)) else None)
        for code in (language_front, language_back)
    }
    for done, (concept, lemmas) in enumerate(concepts, start=1):
        if on_concept is not None:
            on_concept(done)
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
        topics = card_topics(topic_names.get(concept.id, []), concept.word_type)
        meta_text = card_meta_text(concept)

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

            flag_base64 = _flag_base64(lang_code)

            side_data: Dict[str, Any] = {
                "concept_id": concept.id,
                "flag_base64": flag_base64,
                "image_base64": image_base64,
                "phrase": phrase or "",
                "ipa": ipa,
                "ipa_metadata_line": ipa_metadata_line,
                "description": description or "",
                "example_sentence": example_sentence or "",
                "language_code": lang_code,
                "language_name": language_names.get(lang_code),
                "topics": topics,
                "topic_names": topic_names.get(concept.id, []),
                "meta_text": meta_text,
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


def render_flashcards_html(
    sides: List[Dict[str, Any]],
    for_screenshot: bool = False,
    title_card: Optional[Dict[str, Any]] = None,
    end_card: Optional[Dict[str, Any]] = None,
    landscape: bool = False,
) -> str:
    """Render card sides to HTML using the Jinja2 template (single source of styling).
    When for_screenshot is False, uses @page and mm dimensions for print/PDF.
    If title_card is provided, it is rendered as the first page (same card size); end_card,
    when given, as the last (front and back). ``landscape``: A7 on its side (photo beside
    the text, _landscape_styles.html)."""
    if not sides:
        raise ValueError("sides cannot be empty")
    env = Environment(loader=FileSystemLoader(str(_template_dir())))
    template = env.get_template("card.html")
    return template.render(
        sides=sides,
        **font_context(),
        for_screenshot=for_screenshot,
        title_card=title_card,
        end_card=end_card,
        landscape=landscape,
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


def _mirror_grid_cols_for_back_2x4(batch: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Landscape cards stand 2 across, 4 down on A4 portrait, whose long edge is the side:
    flipped over it, left and right swap and nothing turns upside down. So each row of the
    back sheet holds its two backs the other way round."""
    out: List[Dict[str, Any]] = []
    for i in range(0, len(batch), 2):
        out.extend(reversed(batch[i : i + 2]))
    return out


def _chunk_sides_for_a4(
    sides: List[Dict[str, Any]],
    title_card: Optional[Dict[str, Any]] = None,
    landscape: bool = False,
) -> List[Tuple[List[Dict[str, Any]], List[Dict[str, Any]]]]:
    """Split sides (front, back, front, back, ...) into batches of 8 fronts + 8 backs per sheet.
    If title_card is provided, it is the first front and the end card the last; both backs are the title back.
    Backs are row-mirrored so that when the sheet is flipped over the long edge, each front aligns with its back."""
    fronts = sides[0::2]
    backs = sides[1::2]
    if title_card is not None:
        fronts = [title_card] + fronts
        backs = [
            {"is_title_card_back": True, "logo_base64": title_card.get("logo_base64")}
        ] + backs  # single source: _title_card_back_content.html
        end = end_card_for(title_card)
        fronts = fronts + [end]
        backs = backs + [{"is_title_card_back": True, "logo_base64": end["logo_base64"]}]
    sheets: List[Tuple[List[Dict[str, Any]], List[Dict[str, Any]]]] = []
    for i in range(0, len(fronts), CARDS_PER_A4_SHEET):
        f_batch = fronts[i : i + CARDS_PER_A4_SHEET]
        b_batch = backs[i : i + CARDS_PER_A4_SHEET]
        while len(f_batch) < CARDS_PER_A4_SHEET:
            f_batch.append({})
        while len(b_batch) < CARDS_PER_A4_SHEET:
            b_batch.append({})
        b_mirrored = (
            _mirror_grid_cols_for_back_2x4(b_batch)
            if landscape
            else _mirror_grid_rows_for_back_4x2_long_edge(b_batch)
        )
        sheets.append((f_batch, b_mirrored))
    return sheets


def render_flashcards_html_a4(
    sides: List[Dict[str, Any]],
    title_card: Optional[Dict[str, Any]] = None,
    landscape: bool = False,
) -> str:
    """Render card sides as A4 sheets: 8 A7 fronts per page (4×2 on A4 landscape, or 2×4 on
    A4 portrait for landscape cards), then 8 backs for double-sided alignment.
    If title_card is provided, it is the first cell on the first sheet."""
    if not sides:
        raise ValueError("sides cannot be empty")
    sheets = _chunk_sides_for_a4(sides, title_card=title_card, landscape=landscape)
    env = Environment(loader=FileSystemLoader(str(_template_dir())))
    template = env.get_template("card_a4_sheet.html")
    return template.render(
        sheets=[{"fronts": f, "backs": b} for f, b in sheets],
        landscape=landscape,
        **font_context(),
    )


async def _html_to_pdf_print(
    sides: List[Dict[str, Any]],
    arrange_for_a4: bool = False,
    title_card: Optional[Dict[str, Any]] = None,
    landscape: bool = False,
) -> Optional[bytes]:
    """
    Render all cards in a headless browser and print to PDF (vector text, sharp at any zoom).
    When arrange_for_a4 is False: CSS @page 80mm×111mm (A7 plus 3mm bleed), one card per page.
    When True: CSS @page A4 landscape, 8 A7 fronts then 8 backs per sheet.
    Returns None on failure. Requires Chromium: `playwright install chromium` (e.g. in Docker).
    """
    if arrange_for_a4:
        html_string = render_flashcards_html_a4(sides, title_card=title_card, landscape=landscape)
    else:
        html_string = render_flashcards_html(
            sides,
            for_screenshot=False,
            title_card=title_card,
            end_card=end_card_for(title_card),
            landscape=landscape,
        )
    return await html_to_pdf_chromium(html_string)


async def export_flashcards(
    sides: List[Dict[str, Any]],
    arrange_for_a4: bool = False,
    include_title_card: bool = False,
    topic: Optional[str] = None,
    landscape: bool = False,
) -> Tuple[bytes, str, str]:
    """
    Export flashcards: try PDF via headless Chromium print-to-PDF (vector), then WeasyPrint, else HTML.
    When arrange_for_a4 is True, layout is 8 A7 cards per A4 sheet (4×2 landscape) and 8 backs on reverse (aligned).
    When landscape is True, each card lies on its side (photo beside the text); on A4, 2×4 portrait.
    When include_title_card is True and there are 6+ cards, the first card is a title card (title_card.py).
    Returns (body_bytes, media_type, filename). Async so Playwright runs in the asyncio loop.
    """
    if not sides:
        raise ValueError("sides cannot be empty")

    title_card = build_title_card_data(sides, include_title_card=include_title_card, topic=topic)

    if arrange_for_a4:
        html_string = render_flashcards_html_a4(sides, title_card=title_card, landscape=landscape)
    else:
        html_string = render_flashcards_html(
            sides, title_card=title_card, end_card=end_card_for(title_card), landscape=landscape
        )

    # 1) Headless Chromium print-to-PDF (vector text, sharp at any zoom)
    pdf_bytes = await _html_to_pdf_print(
        sides, arrange_for_a4=arrange_for_a4, title_card=title_card, landscape=landscape
    )
    if pdf_bytes is not None:
        logger.info("flashcard export backend=playwright")
        return (_fit_pages(pdf_bytes, arrange_for_a4, landscape), "application/pdf", "flashcards.pdf")

    # 2) WeasyPrint HTML→PDF (may differ from browser rendering)
    pdf_bytes = html_to_pdf_weasyprint(html_string, page_size_a4=arrange_for_a4, landscape=landscape)
    if pdf_bytes is not None:
        logger.info("flashcard export backend=weasyprint")
        return (pdf_bytes, "application/pdf", "flashcards.pdf")

    # 3) Return HTML (production Railpack image has no Chromium / WeasyPrint)
    logger.info("flashcard export backend=html")
    return (html_string.encode("utf-8"), "text/html; charset=utf-8", "flashcards.html")


def _page_size(arrange_for_a4: bool, landscape: bool) -> Tuple[Tuple[float, float], float]:
    """(page size in mm, bleed in mm) of the printed pages."""
    if arrange_for_a4:
        return (A4_PORTRAIT_PAGE_MM if landscape else A4_PAGE_MM), 0.0
    return (A7_LANDSCAPE_PAGE_MM if landscape else A7_PAGE_MM), A7_BLEED_MM


def _fit_pages(pdf_bytes: bytes, arrange_for_a4: bool, landscape: bool = False) -> bytes:
    return fit_and_merge_pdfs([pdf_bytes], *_page_size(arrange_for_a4, landscape))


# A large export is printed in parts of this many cards (a multiple of 8, so A4 sheets
# never break mid-sheet): one browser page never holds more than ~100 photos.
CARDS_PER_PART = 96


def _a7_parts(
    session: Session,
    sides: List[Dict[str, Any]],
    title_card: Optional[Dict[str, Any]],
    landscape: bool = False,
) -> Iterator[Tuple[str, List[Dict[str, Any]]]]:
    per_part = CARDS_PER_PART * 2
    for start in range(0, len(sides), per_part):
        part = sides[start : start + per_part]
        attach_images(session, part)
        last = start + per_part >= len(sides)
        html = render_flashcards_html(
            part,
            title_card=title_card if start == 0 else None,
            end_card=end_card_for(title_card) if last else None,
            landscape=landscape,
        )
        yield html, part


def _a4_parts(
    session: Session,
    sides: List[Dict[str, Any]],
    title_card: Optional[Dict[str, Any]],
    landscape: bool = False,
) -> Iterator[Tuple[str, List[Dict[str, Any]]]]:
    sheets = _chunk_sides_for_a4(sides, title_card=title_card, landscape=landscape)
    per_part = CARDS_PER_PART // CARDS_PER_A4_SHEET
    env = Environment(loader=FileSystemLoader(str(_template_dir())))
    template = env.get_template("card_a4_sheet.html")
    for start in range(0, len(sheets), per_part):
        part_sheets = sheets[start : start + per_part]
        part = [s for f, b in part_sheets for s in f + b if s and "concept_id" in s]
        attach_images(session, part)
        html = template.render(
            sheets=[{"fronts": f, "backs": b} for f, b in part_sheets],
            landscape=landscape,
            **font_context(),
        )
        yield html, part


async def render_pdf_in_parts(
    session: Session,
    sides: List[Dict[str, Any]],
    *,
    arrange_for_a4: bool = False,
    include_title_card: bool = False,
    topic: Optional[str] = None,
    on_part: Optional[Callable[[int, int], None]] = None,
    landscape: bool = False,
) -> bytes:
    """The export as one PDF, printed ``CARDS_PER_PART`` cards at a time in one browser.

    ``sides`` come from ``build_sides(..., with_images=False)``: each part loads its own
    photos and drops them once printed, so memory stays flat up to the 1500-card cap.
    ``topic``: the name of the topic exported, for the title card.
    ``landscape``: A7 on its side, its photo as wide as its text allows (2×4 on A4 portrait).
    ``on_part(cards_done, cards_total)`` is called after each part (the job's progress).
    Raises when Chromium is unavailable or fails: the worker's export has no HTML fallback.
    """
    if not sides:
        raise ValueError("sides cannot be empty")
    total = len(sides) // 2
    title_card: Optional[Dict[str, Any]] = None
    if include_title_card:
        attach_images(session, sides[0 : 2 * MOSAIC_TILES : 2])
        title_card = build_title_card_data(sides, include_title_card=True, topic=topic)
    parts = (
        _a4_parts(session, sides, title_card, landscape)
        if arrange_for_a4
        else _a7_parts(session, sides, title_card, landscape)
    )

    done = 0

    def htmls() -> Iterator[str]:
        nonlocal done
        for html, part in parts:
            yield html
            drop_images(part)
            done += len([s for s in part if s]) // 2
            if on_part is not None:
                on_part(min(done, total), total)

    printed = await html_chunks_to_pdf_chromium(htmls())
    return fit_and_merge_pdfs(printed, *_page_size(arrange_for_a4, landscape))
