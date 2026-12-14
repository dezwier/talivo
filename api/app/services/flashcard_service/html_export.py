"""
Flashcard export service.
Uses HTML/CSS (Jinja2 template) as the single source of styling.
PDF: headless Chromium print-to-PDF (vector text, sharp at any zoom), in the worker
(`flashcard_export` jobs, `render_pdf_in_parts`).
"""
import base64
import logging
from pathlib import Path
from typing import Any, Callable, Dict, Iterator, List, Optional, Sequence, Tuple

from jinja2 import Environment, FileSystemLoader
from sqlmodel import Session, select

from app.models.models import Concept, Language, Lemma
from app.services.concept_service.pack_order import pack_positions
from app.services.flashcard_service.card_images import (
    attach_images,
    drop_images,
    load_concept_images,
)
from app.services.flashcard_service.card_meta import (
    card_meta_text,
    topic_names_by_concept,
)
from app.services.flashcard_service.fonts import font_context
from app.services.flashcard_service.pdf_print import (
    A4_PAGE_MM,
    A4_PORTRAIT_PAGE_MM,
    A7_BLEED_MM,
    A7_LANDSCAPE_PAGE_MM,
    A7_PAGE_MM,
    fit_and_merge_pdfs,
    html_chunks_to_pdf_chromium,
)
from app.services.flashcard_service.service import (
    decode_html_entities,
    get_language_flag_image_path,
    process_arabic_text,
    should_use_unicode_font,
)
from app.services.flashcard_service.title_card import (
    MOSAIC_TILES,
    build_title_card_data,
)
from app.services.image_service.versions import concept_image_asset_paths
from app.services.lemma_service.script import (
    build_lemma_script_payloads,
    get_default_script_text_for_lemma,
)
from app.utils.ipa import normalize_ipa
from app.utils.lemma_word_display import lemma_ipa_and_word_metadata_line
from app.utils.tengwar_transcribe import transcribe_to_tengwar
from app.utils.text_utils import ensure_description_capitalized

logger = logging.getLogger(__name__)

def _template_dir() -> Path:
    return Path(__file__).resolve().parent.parent.parent / "templates" / "flashcards"


def _example_sentence(lemma: Lemma) -> Optional[str]:
    """Example sentence of a word lemma (lemma_word.example_sentence), as on the app card."""
    word = getattr(lemma, "word_features", None)
    raw = (getattr(word, "example_sentence", None) or "").strip() if word else ""
    return decode_html_entities(raw) if raw else None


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
    topic: Optional[str] = None,
) -> List[Dict[str, Any]]:
    """
    Build a list of card sides (front, back, front, back, ...).
    ``language_front`` is the language being learned and ``language_back`` the learner's own
    (the names the app sends). On paper the learner's own language is the card's front and
    the one being learned its back, so each card's sides come native first.
    Each side has: concept_id, flag_base64, image_base64, phrase, ipa, ipa_metadata_line,
    description, example_sentence, language_code, topics, meta_text, pack_position
    (the card's place in its vocab pack, None outside packs).

    ``with_images=False`` leaves the photos out (``attach_images`` adds them later, a part
    at a time); ``on_concept(n)`` is called after each of the n concepts. ``topic``: the name
    of the topic the export was made from; a card that has it prints only that one at its
    top, not its other topics.
    """
    sides: List[Dict[str, Any]] = []
    language_caps_cache: Dict[str, Tuple[bool, bool]] = {}
    # The newest image version per concept (the admin's model list); one query.
    images = (
        load_concept_images(
            concepts, concept_image_asset_paths(session, [c.id for c, _ in concepts])
        )
        if with_images
        else {}
    )
    topic_names = topic_names_by_concept(session, [c.id for c, _ in concepts])
    positions = pack_positions(session, [c.id for c, _ in concepts])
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
        topics = topic_names.get(concept.id, [])
        printed_topics = [topic] if topic and topic in topics else topics
        meta_text = card_meta_text(concept)

        for lemma, lang_code in [(lemma_back, language_back), (lemma_front, language_front)]:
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
            # As in the app: a word starts with a capital ("kat" -> "Kat").
            phrase = ensure_description_capitalized(phrase)
            if should_use_unicode_font(lang_code, phrase):
                phrase = process_arabic_text(phrase)
            ipa = normalize_ipa(decode_html_entities(lemma.ipa) if lemma.ipa else None)
            ipa_metadata_line = lemma_ipa_and_word_metadata_line(
                lemma,
                session,
                language_caps_cache=language_caps_cache,
            )
            desc_raw = (lemma.description or "").strip()
            description = (
                ensure_description_capitalized(decode_html_entities(desc_raw)) if desc_raw else None
            )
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
                "topics": printed_topics,
                "topic_names": topic_names.get(concept.id, []),
                "meta_text": meta_text,
                "pack_position": positions.get(concept.id),
            }
            if lang_code.lower() == "ev":
                # Elvish has two scripts, Latin and Tengwar (which holds the Latin text and
                # is drawn in Tengwar letters). With both, the word is printed in Tengwar
                # and its Latin spelling leads the line under it. The description and the
                # example are Elvish text too, so they are printed in Tengwar either way.
                side_data["description_tengwar"] = transcribe_to_tengwar(lemma.description or "")
                if example_sentence:
                    side_data["example_tengwar"] = transcribe_to_tengwar(example_sentence)
                chosen = {str(c).strip().lower() for c in learning_script_codes or []} & {"latin", "tengwar"}
                if not chosen or "tengwar" in chosen:
                    side_data["phrase_tengwar"] = transcribe_to_tengwar(phrase)
                    if chosen != {"tengwar"}:
                        rest = ipa_metadata_line or (f"/{ipa}/" if ipa else "")
                        side_data["ipa_metadata_line"] = " · ".join(x for x in (phrase, rest) if x)
            sides.append(side_data)
    return sides


def render_flashcards_html(
    sides: List[Dict[str, Any]],
    for_screenshot: bool = False,
    title_card: Optional[Dict[str, Any]] = None,
    closing: Optional[Dict[str, Any]] = None,
    landscape: bool = False,
    font_arabic_base64: str = "",
) -> str:
    """Render card sides to HTML using the Jinja2 template (single source of styling).
    When for_screenshot is False, uses @page and mm dimensions for print/PDF.
    If title_card is provided, it and its guide card are the first pages (same card size);
    ``closing`` (the title card's ``closing``), when given, the last two. ``landscape``: A7 on its side (photo beside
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
        closing=closing,
        landscape=landscape,
        font_arabic_base64=font_arabic_base64
        or (title_card or {}).get("font_arabic_base64")
        or "",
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
    If title_card is provided, it and its guide card are the first two cards and its closing
    card the last (title_card.py).
    Backs are row-mirrored so that when the sheet is flipped over the long edge, each front aligns with its back."""
    fronts = sides[0::2]
    backs = sides[1::2]
    if title_card is not None:
        guide, closing = title_card["guide"], title_card["closing"]
        fronts = [title_card, guide["front"]] + fronts + [closing["front"]]
        backs = [title_card["back"], guide["back"]] + backs + [closing["back"]]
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
        font_arabic_base64=(title_card or {}).get("font_arabic_base64") or "",
        **font_context(),
    )


def _page_size(arrange_for_a4: bool, landscape: bool) -> Tuple[Tuple[float, float], float]:
    """(page size in mm, bleed in mm) of the printed pages."""
    if arrange_for_a4:
        return (A4_PORTRAIT_PAGE_MM if landscape else A4_PAGE_MM), 0.0
    return (A7_LANDSCAPE_PAGE_MM if landscape else A7_PAGE_MM), A7_BLEED_MM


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
            closing=title_card["closing"] if title_card and last else None,
            landscape=landscape,
            font_arabic_base64=(title_card or {}).get("font_arabic_base64", "") if last else "",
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
            # Only the first and the last sheets have cards with text of their own.
            font_arabic_base64=(title_card or {}).get("font_arabic_base64", "")
            if start == 0 or start + per_part >= len(sheets)
            else "",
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
        # The mosaic shows the earliest cards that have a photo: a card without one is
        # passed over for the next, not left out of a mosaic that then repeats itself.
        fronts = sides[0::2]
        with_photo = concept_image_asset_paths(session, [s["concept_id"] for s in fronts])
        attach_images(session, [s for s in fronts if s["concept_id"] in with_photo][:MOSAIC_TILES])
        title_card = build_title_card_data(
            sides, include_title_card=True, topic=topic, landscape=landscape
        )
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
