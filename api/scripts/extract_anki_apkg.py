#!/usr/bin/env python3
"""Extract Oxford-style Anki .apkg decks into JSON Lines.

An .apkg file is a ZIP archive with a SQLite database (collection.anki21 or
collection.anki2). This script reads note fields and emits structured records
with plain-text definitions and examples (HTML is stripped). By default each
dictionary sense becomes its own JSONL row (cefr, lemma, word_type, meaning, …).

Usage:
    cd api && python scripts/extract_anki_apkg.py \\
        --apkg /path/to/deck.apkg \\
        --output scripts/data/oxford_3000.jsonl

    # Small sample for inspection:
    cd api && python scripts/extract_anki_apkg.py \\
        --apkg /path/to/deck.apkg \\
        --output scripts/data/oxford_3000_sample.jsonl \\
        --limit 25
"""
from __future__ import annotations

import argparse
import json
import re
import sqlite3
import sys
import tempfile
import zipfile
from html import unescape
from html.parser import HTMLParser
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from split_words_by_cefr import load_cefr_index

DEFAULT_WORDS_TXT = _SCRIPTS_DIR / "data" / "words.txt"
DEFAULT_APKG = _SCRIPTS_DIR / "data" / "English_The_Oxford_3000_Most_Important_Words.apkg"

# Anki model field names -> canonical keys used in note_to_record
ANKI_TO_CANONICAL: dict[str, str] = {
    "word": "word",
    "wordtype": "word_type",
    "phonetic": "phonetic",
    "example": "example",
    "sound": "sound",
    "image": "image",
    "meaning": "meaning",
    "content": "meaning",
    "copyright": "copyright",
}

# Anki/Oxford word_type labels -> POS tags in words.txt
ANKI_POS_TO_WORDS: dict[str, str] = {
    "verb": "v.",
    "noun": "n.",
    "adjective": "adj.",
    "adverb": "adv.",
    "preposition": "prep.",
    "conjunction": "conj.",
    "determiner": "det.",
    "pronoun": "pron.",
    "exclamation": "exclam.",
    "number": "number",
    "modal verb": "modal v.",
    "auxiliary verb": "auxiliary v.",
    "phrasal verb": "v.",
    "infinitive marker": "infinitive marker",
    "ordinal number": "number",
    "linking verb": "v.",
    "definite article": "det.",
}

AUDIO_URL_RE = re.compile(
    r"https://www\.oxfordlearnersdictionaries\.com/media/english/(uk|us)_pron/[^\s\"'>]+\.mp3"
)
HREF_RE = re.compile(r"""href=["']([^"']+)["']""", re.IGNORECASE)
IMG_SRC_RE = re.compile(r"""<img[^>]+src=["']([^"']+)["']""", re.IGNORECASE)
GOOGLE_SEARCH_Q_RE = re.compile(r"""[?&]q=([^&"']+)""", re.IGNORECASE)
CLOZE_RE = re.compile(r"\{\{c\d+::([^}]+)\}\}", re.IGNORECASE)
PHONETIC_PART_RE = re.compile(r"/[^/]+/")
CONTENT_MEANING_RE = re.compile(
    r'<li([^>]*class="[^"]*content-meaning[^"]*"[^>]*)>(.*?)</li>',
    re.IGNORECASE | re.DOTALL,
)
NEXT_CONTENT_MEANING_RE = re.compile(
    r'<li[^>]*class="[^"]*content-meaning',
    re.IGNORECASE,
)
CONTENT_EXAMPLE_IN_BLOCK_RE = re.compile(
    r'<li[^>]*class="[^"]*content-example[^"]*"[^>]*>(.*?)</li>',
    re.IGNORECASE | re.DOTALL,
)
IDIOM_PREFIX_RE = re.compile(
    r"^(?:"
    r"to (?:be|have|do|get|give|make|enjoy|hurt|dismiss|allow|stop|bring|used)|"
    r"if you |"
    r"when you |"
    r"used to (?:say|describe|give|refer|show)|"
    r"a person who |"
    r"\(you cannot\)|"
    r"what usually happens|"
    r"in or since |"
    r"very much older than |"
    r"old enough to |"
    r"money that is |"
    r"an older person who |"
    r"an old[- ]fashioned |"
    r"the old |"
    r"as .+ as not|"
    r"every so often|"
    r"once too often|"
    r"the way to |"
    r"a series of |"
    r"you(?:'ve| have) tried"
    r")",
    re.IGNORECASE,
)
IDIOM_SUBSTRINGS = (
    "'s sake",
    " too often",
    " as not",
    "more often than not",
    "once too often",
)


class _TextExtractor(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self._chunks: list[str] = []

    def handle_data(self, data: str) -> None:
        text = data.strip()
        if text:
            self._chunks.append(text)

    def text(self) -> str:
        return unescape(" ".join(self._chunks))


def strip_html(html: str) -> str:
    if not html or "<" not in html:
        return html.strip()
    parser = _TextExtractor()
    parser.feed(html)
    return re.sub(r"\s+", " ", parser.text()).strip()


def parse_word_type(raw: str) -> str:
    return raw.strip().strip("()").lower()


def parse_phonetics(raw: str) -> dict[str, str | None]:
    parts = PHONETIC_PART_RE.findall(raw or "")
    if not parts:
        return {"uk": None, "us": None, "raw": raw.strip() or None}
    uk = parts[0] if len(parts) > 0 else None
    us = parts[1] if len(parts) > 1 else parts[0]
    return {"uk": uk, "us": us, "raw": raw.strip() or None}


def parse_audio_urls(sound_html: str) -> dict[str, str | None]:
    urls: dict[str, str | None] = {"uk": None, "us": None}
    for match in AUDIO_URL_RE.finditer(sound_html or ""):
        url = match.group(0)
        region = match.group(1)
        urls[region] = url
    return urls


def parse_image(image_html: str) -> dict[str, str | None]:
    """Anki Image field: Google Images search link and/or Oxford illustration URL."""
    raw = (image_html or "").strip()
    if not raw:
        return {
            "google_search_url": None,
            "google_search_query": None,
            "image_url": None,
        }

    google_search_url: str | None = None
    google_search_query: str | None = None
    href_match = HREF_RE.search(raw)
    if href_match:
        google_search_url = unescape(href_match.group(1))
        q_match = GOOGLE_SEARCH_Q_RE.search(google_search_url)
        if q_match:
            google_search_query = unescape(q_match.group(1).replace("+", " "))

    image_url: str | None = None
    img_match = IMG_SRC_RE.search(raw)
    if img_match:
        image_url = unescape(img_match.group(1))

    return {
        "google_search_url": google_search_url,
        "google_search_query": google_search_query,
        "image_url": image_url,
    }


def parse_cloze_examples(example_html: str) -> list[dict[str, str]]:
    examples: list[dict[str, str]] = []
    for li in re.findall(
        r'<li[^>]*class="content-example"[^>]*>(.*?)</li>',
        example_html or "",
        flags=re.IGNORECASE | re.DOTALL,
    ):
        cloze_match = CLOZE_RE.search(li)
        cloze = cloze_match.group(1) if cloze_match else None
        text = strip_html(CLOZE_RE.sub(cloze or "", li))
        if text:
            examples.append({"text": text, "cloze": cloze})
    return examples


def is_idiom_gloss(gloss: str, example_count: int) -> bool:
    """Heuristic: idioms/phrases in the Anki HTML lack a separate 'Idioms' section."""
    text = gloss.strip()
    if not text:
        return False
    lower = text.lower()

    # Short subsenses without examples (e.g. "very old; ancient") are not idioms.
    if example_count == 0 and len(text) < 55:
        if ";" in text and not IDIOM_PREFIX_RE.match(text):
            return False
        if (
            re.match(r"^(?:old |a |an |the )[\w-]+", text, re.IGNORECASE)
            and "somebody" not in lower
            and "something" not in lower
        ):
            return False

    if IDIOM_PREFIX_RE.match(text):
        return True
    if any(fragment in lower for fragment in IDIOM_SUBSTRINGS):
        return True

    # Phrase-shaped gloss, usually idiom/proverb, especially without examples.
    if example_count == 0 and len(text) > 65:
        if lower.startswith(("to ", "if ", "used to ", "when ", "a person")):
            return True
        if "somebody" in lower or "something" in lower:
            return True

    return False


def parse_definitions(meaning_html: str) -> list[dict[str, object]]:
    """Pull sense glosses and examples from Meaning HTML.

    Examples usually sit in a following <ul class="content-circle">, not inside the
    <li class="content-meaning"> itself.
    """
    html = meaning_html or ""
    senses: list[dict[str, object]] = []
    for match in CONTENT_MEANING_RE.finditer(html):
        attrs, body = match.group(1), match.group(2)
        if "content-meaning-type" in attrs:
            continue
        gloss = strip_html(body)
        if not gloss:
            continue
        rest = html[match.end() :]
        next_meaning = NEXT_CONTENT_MEANING_RE.search(rest)
        block = rest[: next_meaning.start()] if next_meaning else rest
        examples: list[str] = []
        for example_match in CONTENT_EXAMPLE_IN_BLOCK_RE.finditer(block):
            example = strip_html(example_match.group(1))
            if example:
                examples.append(example)
        senses.append(
            {
                "gloss": gloss,
                "examples": examples,
                "is_idiom": is_idiom_gloss(gloss, len(examples)),
            }
        )
    return senses


def anki_word_type_to_pos_keys(word_type: str) -> list[str]:
    if not word_type.strip():
        return []
    keys: list[str] = []
    for part in (p.strip() for p in word_type.split(",")):
        pos = ANKI_POS_TO_WORDS.get(part)
        if pos:
            keys.append(pos.lower())
    return keys


def lookup_cefr(
    lemma: str,
    word_type: str,
    cefr_index: dict[tuple[str, str], str],
) -> str | None:
    """Left-join CEFR from words.txt on (lemma, part of speech)."""
    pos_keys = anki_word_type_to_pos_keys(word_type)
    if not pos_keys:
        return None
    levels = [
        cefr_index[(lemma.lower(), pos_key)]
        for pos_key in pos_keys
        if (lemma.lower(), pos_key) in cefr_index
    ]
    if not levels:
        return None
    unique = set(levels)
    return levels[0] if len(unique) == 1 else None


def explode_by_meaning(
    record: dict[str, object],
    cefr: str,
    *,
    exclude_idioms: bool = True,
) -> list[dict[str, object]]:
    """One output row per dictionary sense (gloss)."""
    definitions = record.get("definitions")
    if not isinstance(definitions, list):
        definitions = []

    shared = {
        key: value
        for key, value in record.items()
        if key not in ("definitions", "meaning_text", "lemma", "word_type")
    }

    rows: list[dict[str, object]] = []
    for index, sense in enumerate(definitions):
        if not isinstance(sense, dict):
            continue
        gloss = sense.get("gloss")
        if not gloss or not str(gloss).strip():
            continue
        if exclude_idioms and sense.get("is_idiom"):
            continue
        examples = sense.get("examples")
        rows.append(
            {
                "cefr": cefr,
                "lemma": record["lemma"],
                "word_type": record["word_type"],
                "meaning": str(gloss).strip(),
                "examples": examples if isinstance(examples, list) else [],
                "sense_index": index,
                **shared,
            }
        )

    if not rows:
        fallback = record.get("meaning_text")
        if fallback and str(fallback).strip():
            rows.append(
                {
                    "cefr": cefr,
                    "lemma": record["lemma"],
                    "word_type": record["word_type"],
                    "meaning": str(fallback).strip(),
                    "examples": [],
                    "sense_index": 0,
                    **shared,
                }
            )
    return rows


def model_field_names(conn: sqlite3.Connection) -> list[str]:
    models = json.loads(conn.execute("SELECT models FROM col").fetchone()[0])
    model = next(iter(models.values()))
    return [field["name"] for field in model["flds"]]


def flds_to_fields(flds: str, anki_field_names: list[str]) -> dict[str, str]:
    parts = flds.split("\x1f")
    if len(parts) < len(anki_field_names):
        parts.extend([""] * (len(anki_field_names) - len(parts)))
    fields: dict[str, str] = {}
    for anki_name, value in zip(anki_field_names, parts, strict=False):
        key = ANKI_TO_CANONICAL.get(anki_name.strip().lower().replace(" ", "_"), "")
        if key:
            fields[key] = value
    return fields


def note_to_record(
    guid: str, tags: str, flds: str, anki_field_names: list[str]
) -> dict[str, object]:
    fields = flds_to_fields(flds, anki_field_names)
    meaning_html = fields.get("meaning", "")

    return {
        "lemma": fields.get("word", "").strip().lower(),
        "headword": fields.get("word", "").strip(),
        "word_type": parse_word_type(fields.get("word_type", "")),
        "phonetic": parse_phonetics(fields.get("phonetic", "")),
        "audio": parse_audio_urls(fields.get("sound", "")),
        "image": parse_image(fields.get("image", "")),
        "cloze_examples": parse_cloze_examples(fields.get("example", "")),
        "definitions": parse_definitions(meaning_html),
        "meaning_text": strip_html(meaning_html),
        "copyright": strip_html(fields.get("copyright", "")),
        "anki_guid": guid,
        "anki_tags": [t for t in tags.split() if t],
        "source": "oxford_3000_anki",
    }


def open_notes_db(apkg_path: Path) -> tuple[sqlite3.Connection, tempfile.TemporaryDirectory]:
    tmp = tempfile.TemporaryDirectory(prefix="apkg_extract_")
    with zipfile.ZipFile(apkg_path) as zf:
        zf.extractall(tmp.name)
    extracted = Path(tmp.name)
    db_name = "collection.anki21" if (extracted / "collection.anki21").exists() else "collection.anki2"
    conn = sqlite3.connect(extracted / db_name)
    return conn, tmp


def _lemma_from_flds_sql() -> str:
    """SQLite expression for the first Anki field (headword)."""
    sep = "char(31)"
    return f"lower(trim(substr(flds, 1, instr(flds, {sep}) - 1)))"


def extract_records(
    apkg_path: Path,
    *,
    limit: int | None,
    lemmas: list[str] | None,
) -> list[dict[str, object]]:
    conn, tmp = open_notes_db(apkg_path)
    try:
        anki_field_names = model_field_names(conn)
        lemma_expr = _lemma_from_flds_sql()
        query = f"SELECT guid, tags, flds FROM notes ORDER BY {lemma_expr}"
        params: list[object] = []
        if lemmas:
            placeholders = ", ".join("?" for _ in lemmas)
            normalized = [lemma.strip().lower() for lemma in lemmas]
            query = (
                f"SELECT guid, tags, flds FROM notes "
                f"WHERE {lemma_expr} IN ({placeholders}) "
                f"ORDER BY {lemma_expr}"
            )
            params = normalized
        elif limit is not None:
            query += " LIMIT ?"
            params.append(int(limit))
        rows = conn.execute(query, params).fetchall()
    finally:
        conn.close()
        tmp.cleanup()
    return [
        note_to_record(guid, tags, flds, anki_field_names) for guid, tags, flds in rows
    ]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--apkg",
        type=Path,
        default=DEFAULT_APKG,
        help=f"Path to .apkg file (default: {DEFAULT_APKG.name})",
    )
    parser.add_argument("--output", type=Path, required=True, help="Output .jsonl path")
    parser.add_argument("--limit", type=int, default=None, help="Max notes to export")
    parser.add_argument(
        "--lemmas",
        nargs="+",
        default=None,
        help="Export only these headwords (case-insensitive)",
    )
    parser.add_argument(
        "--words-txt",
        type=Path,
        default=DEFAULT_WORDS_TXT,
        help="Oxford word list for CEFR join; rows without a match are omitted",
    )
    parser.add_argument(
        "--no-cefr",
        action="store_true",
        help="Skip CEFR join from words.txt",
    )
    parser.add_argument(
        "--no-explode-meanings",
        action="store_true",
        help="Keep one row per Anki card with a definitions array",
    )
    parser.add_argument(
        "--include-idioms",
        action="store_true",
        help="Keep idiom/phrase senses (default: exclude via gloss heuristics)",
    )
    args = parser.parse_args()

    if not args.apkg.is_file():
        raise SystemExit(f"File not found: {args.apkg}")
    if args.lemmas and args.limit:
        raise SystemExit("Use either --lemmas or --limit, not both.")

    cefr_index: dict[tuple[str, str], str] | None = None
    if not args.no_cefr:
        if not args.words_txt.is_file():
            raise SystemExit(f"words.txt not found: {args.words_txt}")
        cefr_index = load_cefr_index(args.words_txt)

    records = extract_records(args.apkg, limit=args.limit, lemmas=args.lemmas)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    written = 0
    skipped_cards = 0
    skipped_dup_senses = 0
    skipped_idioms = 0
    seen_sense_keys: set[tuple[str, str, str, str]] = set()
    exclude_idioms = not args.include_idioms
    with args.output.open("w", encoding="utf-8") as out:
        for record in records:
            if cefr_index is not None:
                cefr = lookup_cefr(
                    str(record["lemma"]), str(record["word_type"]), cefr_index
                )
                if cefr is None:
                    skipped_cards += 1
                    continue
            elif args.no_cefr:
                cefr = None
            else:
                cefr = None

            if args.no_explode_meanings:
                lines = [
                    {
                        "cefr": cefr,
                        "lemma": record["lemma"],
                        "word_type": record["word_type"],
                        **{
                            k: v
                            for k, v in record.items()
                            if k not in ("lemma", "word_type")
                        },
                    }
                ]
            else:
                if cefr is None:
                    raise SystemExit("Meaning explosion requires CEFR join (omit --no-cefr).")
                definitions = record.get("definitions")
                if isinstance(definitions, list) and exclude_idioms:
                    skipped_idioms += sum(
                        1
                        for sense in definitions
                        if isinstance(sense, dict) and sense.get("is_idiom")
                    )
                lines = explode_by_meaning(
                    record, cefr, exclude_idioms=exclude_idioms
                )

            for line in lines:
                if not args.no_explode_meanings:
                    dedupe_key = (
                        str(line["cefr"]),
                        str(line["lemma"]),
                        str(line["word_type"]),
                        str(line["meaning"]),
                    )
                    if dedupe_key in seen_sense_keys:
                        skipped_dup_senses += 1
                        continue
                    seen_sense_keys.add(dedupe_key)

                out.write(json.dumps(line, ensure_ascii=False) + "\n")
                written += 1

    msg = f"Wrote {written} record(s) to {args.output}"
    if cefr_index is not None:
        msg += f" (skipped {skipped_cards} cards without a words.txt match)"
    if skipped_dup_senses:
        msg += f" (skipped {skipped_dup_senses} duplicate sense rows)"
    if skipped_idioms:
        msg += f" (skipped {skipped_idioms} idiom/phrase senses)"
    print(msg)


if __name__ == "__main__":
    main()
