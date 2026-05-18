#!/usr/bin/env python3
"""Generate British-English dictionary senses for Oxford words.txt via Gemini.

Reads api/scripts/data/words.txt (lemma + part-of-speech + Oxford CEFR hints).
Homograph glosses in parentheses (e.g. ``bank (money)``) are stripped to the base lemma
(``bank``); senses in the output disambiguate instead.

Calls Gemini in batches with a fixed instruction prefix (implicit context caching),
and writes one TSV line per distinct sense:

    CEFR<TAB>lemma<TAB>word_type<TAB>meaning<TAB>example

Resume: completed lemmas are tracked in ``<output>.progress``; re-run skips them.

Output rows are filtered to word types listed in words.txt for each lemma.
``--overwrite`` requires ``--confirm-delete`` and creates a ``.bak`` backup first.
``--prune-only`` drops invalid POS, dedupes senses (lemma + word_type + meaning), rebuilds progress.

Usage:
    cd api && python scripts/generate_word_meanings.py
    cd api && python scripts/generate_word_meanings.py --limit 20
    cd api && python scripts/generate_word_meanings.py --overwrite
"""
from __future__ import annotations

import argparse
import json
import logging
import re
import shutil
import signal
import sys
from datetime import datetime, timezone
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path

API_ROOT = Path(__file__).resolve().parents[1]
SCRIPTS_DIR = Path(__file__).resolve().parent
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from app.core.config import settings
from app.services.llm_service import call_gemini_api
from split_words_by_cefr import merge_raw_lines, parse_line

logger = logging.getLogger(__name__)

DEFAULT_INPUT = SCRIPTS_DIR / "data" / "words.txt"
DEFAULT_OUTPUT = SCRIPTS_DIR / "data" / "word_meanings.txt"

CEFR_ORDER = {"A1": 0, "A2": 1, "B1": 2, "B2": 3, "C1": 4, "C2": 5}
VALID_CEFR = frozenset(CEFR_ORDER)

# Oxford list disambiguators: "bank (money)" -> "bank"
_LEMMA_DISAMBIG_RE = re.compile(r"^(.+?)\s+\([^)]+\)$")

# words.txt POS tag -> canonical word_type for output
POS_TO_WORD_TYPE: dict[str, str] = {
    "v.": "verb",
    "n.": "noun",
    "adj.": "adjective",
    "adv.": "adverb",
    "prep.": "preposition",
    "conj.": "conjunction",
    "det.": "determiner",
    "pron.": "pronoun",
    "exclam.": "exclamation",
    "number": "number",
    "modal v.": "modal verb",
    "infinitive marker": "infinitive marker",
    "auxiliary v.": "auxiliary verb",
}

# Fixed prefix length target for implicit caching; batch word list is appended after delimiter.
_BATCH_WORDS_DELIM = "\n\nWords to define in this batch (JSON array):\n"

_SYSTEM_INSTRUCTION = """You are a senior lexicographer preparing learner dictionary entries for a \
flashcard app. Write in British English (BrE spelling and usage). Style and thoroughness should match \
the Oxford Advanced Learner's Dictionary: clear, official, learner-friendly definitions using \
controlled defining vocabulary; include grammatical patterns (e.g. somebody/something) where natural.

For each input word, use ONLY the parts of speech listed in allowed_word_types / oxford_pos — never add \
a word type that is not on the list (e.g. do not output verb if only noun is listed). Split into \
separate senses only within the same word_type when a learner would want separate flashcards: distinct, \
non-overlapping meanings that are not mere collocations or trivial nuances. Do NOT explode into dozens \
of subsenses; merge near-synonymous or rare subsenses. Typical words have 1–3 senses per listed \
part of speech; only common headwords may have more.

Each sense needs:
- word_type: exactly one from the allowed list for that word
- cefr: A1, A2, B1, B2, C1, or C2 — difficulty for that sense (may differ from the Oxford list hint)
- meaning: a single clear dictionary definition (no labels like "synonym"; no encyclopaedic notes)
- example: one natural BrE example sentence illustrating that sense (8–16 words; use the headword; be concise)

Output only valid JSON matching the schema given in the user message. No markdown fences."""

_STATIC_USER_PREFIX = """Return a JSON object with exactly one key "words", whose value is an array parallel \
to the input batch. Each element:
{
  "lemma": "<headword>",
  "senses": [
    {
      "word_type": "<one allowed POS for this lemma>",
      "cefr": "A1"|"A2"|"B1"|"B2"|"C1"|"C2",
      "meaning": "<dictionary definition>",
      "example": "<one example sentence>"
    }
  ]
}

Rules:
- word_type on every sense MUST be one of allowed_word_types only; never introduce a POS that is not listed.
- Include every listed word_type at least once (one or more senses per listed POS, never zero).
- Extra senses are only allowed by splitting meanings within the same listed word_type (never a new POS).
- Split only clearly distinct senses (separate flashcards); do not list every subsense from a full dictionary.
- Definitions must be exhaustive for learners but concise (one or two clauses).
- Examples must be grammatical British English and clearly show the sense.

Example input item:
{"lemma": "bank", "oxford_pos": [{"word_type": "noun", "cefr_hint": "A1"}, {"word_type": "noun", "cefr_hint": "B1"}, {"word_type": "verb", "cefr_hint": "B2"}]}

Example output item (illustrative):
{"lemma": "bank", "senses": [
  {"word_type": "noun", "cefr": "A1", "meaning": "an organization that provides financial services", "example": "I need to go to the bank this afternoon."},
  {"word_type": "noun", "cefr": "B1", "meaning": "ground at the side of a river or lake", "example": "We had a picnic on the river bank."},
  {"word_type": "verb", "cefr": "B2", "meaning": "to put money into a bank account", "example": "She banks her salary every month."}
]}
"""

_DEFAULT_BATCH_SIZE = 5
_MAX_OUTPUT_TOKENS = 32768
_REQUEST_TIMEOUT = 120
# Gemini 3 defaults to heavy internal reasoning; "low" cuts thinking-token cost sharply.
_DEFAULT_THINKING_LEVEL = "low"


def resolve_thinking_level(model_name: str | None, explicit: str | None) -> str | None:
    """Return thinkingLevel for Gemini 3+ models, or None to omit (2.5, off)."""
    if explicit and explicit.strip().lower() in ("off", "none", ""):
        return None
    level = (explicit or _DEFAULT_THINKING_LEVEL).strip().lower()
    resolved = (model_name or settings.gemini_model or "").strip().lower()
    if "gemini-3" in resolved or "3.1-flash" in resolved or "3-flash" in resolved:
        return level
    return None


@dataclass
class OxfordPosHint:
    word_type: str
    cefr_hint: str


@dataclass
class LemmaBatchItem:
    lemma: str
    oxford_pos: list[OxfordPosHint]


@dataclass
class OutputRow:
    cefr: str
    lemma: str
    word_type: str
    meaning: str
    example: str

    def sort_key(self) -> tuple:
        return (
            CEFR_ORDER.get(self.cefr.upper(), 99),
            self.lemma.lower(),
            self.word_type.lower(),
            self.meaning.lower(),
        )

    def to_tsv(self) -> str:
        return "\t".join(
            _sanitize_field(x)
            for x in (self.cefr.upper(), self.lemma, self.word_type, self.meaning, self.example)
        )


@dataclass
class RunStats:
    batches_ok: int = 0
    batches_failed: int = 0
    lemmas_done: int = 0
    rows_written: int = 0
    total_prompt_tokens: int = 0
    total_output_tokens: int = 0
    total_cached_tokens: int = 0
    total_cost_usd: float = 0.0
    interrupted: bool = False

    def add_usage(self, usage: dict) -> None:
        self.total_prompt_tokens += int(usage.get("prompt_tokens", 0) or 0)
        self.total_output_tokens += int(usage.get("output_tokens", 0) or 0)
        self.total_cached_tokens += int(usage.get("cached_content_token_count", 0) or 0)
        self.total_cost_usd += float(usage.get("cost_usd", 0) or 0.0)


def _sanitize_field(text: str) -> str:
    return " ".join(str(text).replace("\t", " ").replace("\r", " ").split())


def normalize_lemma(head: str) -> str:
    """Drop Oxford parenthetical glosses; meanings disambiguate homographs."""
    s = head.strip()
    match = _LEMMA_DISAMBIG_RE.match(s)
    return match.group(1).strip() if match else s


def pos_tag_to_word_type(pos: str) -> str:
    key = pos.strip().lower()
    if key in POS_TO_WORD_TYPE:
        return POS_TO_WORD_TYPE[key]
    if key.endswith("."):
        return POS_TO_WORD_TYPE.get(key, key.rstrip("."))
    return key


def load_lemma_items(source: Path) -> list[LemmaBatchItem]:
    by_lemma: dict[str, list[OxfordPosHint]] = defaultdict(list)
    for raw in merge_raw_lines(source.read_text().splitlines()):
        for head, pos, level in parse_line(raw):
            lemma = normalize_lemma(head)
            wt = pos_tag_to_word_type(pos)
            hint = OxfordPosHint(word_type=wt, cefr_hint=level.upper())
            existing = by_lemma[lemma]
            if not any(h.word_type == wt and h.cefr_hint == hint.cefr_hint for h in existing):
                existing.append(hint)
    items = [LemmaBatchItem(lemma=lemma, oxford_pos=hints) for lemma, hints in sorted(by_lemma.items())]
    return items


def load_allowed_pos_index(source: Path) -> dict[str, set[str]]:
    """lemma (lower) -> word types permitted by words.txt."""
    index: dict[str, set[str]] = defaultdict(set)
    for item in load_lemma_items(source):
        for hint in item.oxford_pos:
            index[item.lemma.lower()].add(hint.word_type)
    return dict(index)


def filter_rows_to_allowed_pos(
    rows: list[OutputRow],
    allowed_index: dict[str, set[str]],
) -> tuple[list[OutputRow], list[OutputRow]]:
    """Drop senses whose word_type is not listed in words.txt for that lemma."""
    kept: list[OutputRow] = []
    dropped: list[OutputRow] = []
    for row in rows:
        allowed = allowed_index.get(row.lemma.lower())
        if allowed is None or row.word_type in allowed:
            kept.append(row)
        else:
            dropped.append(row)
    return kept, dropped


def sense_dedup_key(row: OutputRow) -> tuple[str, str, str]:
    """Identity for a sense: lemma + word_type + meaning text."""
    return (
        row.lemma.lower(),
        row.word_type.lower(),
        " ".join(row.meaning.lower().split()),
    )


def dedupe_sense_rows(rows: list[OutputRow]) -> tuple[list[OutputRow], int]:
    """Keep first occurrence (sort order) of each lemma + word_type + meaning."""
    sorted_rows = sorted(rows, key=lambda r: r.sort_key())
    seen: set[tuple[str, str, str]] = set()
    kept: list[OutputRow] = []
    removed = 0
    for row in sorted_rows:
        key = sense_dedup_key(row)
        if key in seen:
            removed += 1
            continue
        seen.add(key)
        kept.append(row)
    return kept, removed


def chunk_batches(items: list[LemmaBatchItem], batch_size: int) -> list[list[LemmaBatchItem]]:
    return [items[i : i + batch_size] for i in range(0, len(items), batch_size)]


def batch_to_json_payload(batch: list[LemmaBatchItem]) -> list[dict]:
    payload: list[dict] = []
    for item in batch:
        allowed = sorted({h.word_type for h in item.oxford_pos})
        payload.append(
            {
                "lemma": item.lemma,
                "allowed_word_types": allowed,
                "oxford_pos": [
                    {"word_type": h.word_type, "cefr_hint": h.cefr_hint} for h in item.oxford_pos
                ],
            }
        )
    return payload


def build_user_prompt(batch: list[LemmaBatchItem]) -> str:
    return _STATIC_USER_PREFIX + _BATCH_WORDS_DELIM + json.dumps(
        batch_to_json_payload(batch), ensure_ascii=False, separators=(",", ":")
    )


def load_progress(path: Path) -> set[str]:
    if not path.is_file():
        return set()
    return {
        normalize_lemma(line).lower()
        for line in path.read_text().splitlines()
        if line.strip()
    }


def append_progress(path: Path, lemmas: list[str]) -> None:
    with path.open("a", encoding="utf-8") as fh:
        for lemma in lemmas:
            fh.write(f"{normalize_lemma(lemma).lower()}\n")


def rewrite_progress_normalized(path: Path) -> int:
    """Collapse legacy progress keys (e.g. bank (money)) to base lemmas. Returns lines removed."""
    if not path.is_file():
        return 0
    raw = [line.strip() for line in path.read_text().splitlines() if line.strip()]
    normalized = sorted({normalize_lemma(line).lower() for line in raw})
    removed = len(raw) - len(normalized)
    if removed:
        path.write_text("\n".join(normalized) + "\n", encoding="utf-8")
    return removed


def parse_llm_rows(batch: list[LemmaBatchItem], llm_data: dict) -> list[OutputRow]:
    if not isinstance(llm_data, dict):
        raise ValueError("response is not a JSON object")
    words = llm_data.get("words")
    if not isinstance(words, list):
        raise ValueError('missing "words" array')

    if len(words) != len(batch):
        raise ValueError(f"expected {len(batch)} word objects, got {len(words)}")

    rows: list[OutputRow] = []
    for item_obj, batch_item in zip(words, batch, strict=True):
        if not isinstance(item_obj, dict):
            raise ValueError("word entry is not an object")
        lemma = normalize_lemma(str(item_obj.get("lemma", "")).strip())
        if lemma.lower() != batch_item.lemma.lower():
            raise ValueError(f"lemma mismatch: expected {batch_item.lemma!r}, got {lemma!r}")

        senses = item_obj.get("senses")
        if not isinstance(senses, list) or not senses:
            raise ValueError(f"no senses for {lemma!r}")

        allowed_types = {h.word_type for h in batch_item.oxford_pos}
        seen_types: set[str] = set()

        for sense in senses:
            if not isinstance(sense, dict):
                raise ValueError(f"invalid sense for {lemma!r}")
            word_type = str(sense.get("word_type", "")).strip().lower()
            if word_type not in allowed_types:
                raise ValueError(
                    f"word_type {word_type!r} not allowed for {lemma!r} "
                    f"(allowed: {sorted(allowed_types)})"
                )
            cefr = str(sense.get("cefr", "")).strip().upper()
            if cefr not in VALID_CEFR:
                raise ValueError(f"invalid CEFR {cefr!r} for {lemma!r}")
            meaning = str(sense.get("meaning", "")).strip()
            example = str(sense.get("example", "")).strip()
            if not meaning or not example:
                raise ValueError(f"empty meaning/example for {lemma!r}")
            seen_types.add(word_type)
            rows.append(
                OutputRow(
                    cefr=cefr,
                    lemma=batch_item.lemma,
                    word_type=word_type,
                    meaning=meaning,
                    example=example,
                )
            )

        missing = allowed_types - seen_types
        if missing:
            raise ValueError(f"lemma {lemma!r} missing senses for: {sorted(missing)}")

    kept, dropped = filter_rows_to_allowed_pos(
        rows, {item.lemma.lower(): {h.word_type for h in item.oxford_pos} for item in batch}
    )
    if dropped:
        raise ValueError(
            f"model returned disallowed POS: "
            f"{[(r.lemma, r.word_type) for r in dropped]}"
        )
    return kept


def read_output_rows(path: Path) -> list[OutputRow]:
    if not path.is_file():
        return []
    rows: list[OutputRow] = []
    for line in path.read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 5:
            logger.warning("skipping malformed line: %r", line[:80])
            continue
        cefr, lemma, word_type, meaning, example = parts
        rows.append(
            OutputRow(
                cefr=cefr.strip().upper(),
                lemma=normalize_lemma(lemma.strip()),
                word_type=word_type.strip().lower(),
                meaning=meaning.strip(),
                example=example.strip(),
            )
        )
    return rows


def write_sorted_output(path: Path, rows: list[OutputRow]) -> None:
    rows, _ = dedupe_sense_rows(rows)
    sorted_rows = sorted(rows, key=lambda r: r.sort_key())
    text = "\n".join(r.to_tsv() for r in sorted_rows)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(text + ("\n" if sorted_rows else ""), encoding="utf-8")
    tmp.replace(path)


def backup_file(path: Path) -> Path | None:
    if not path.is_file() or path.stat().st_size == 0:
        return None
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    dest = path.with_name(f"{path.name}.{stamp}.bak")
    shutil.copy2(path, dest)
    return dest


def clean_output_rows(
    output: Path,
    progress_file: Path,
    allowed_index: dict[str, set[str]],
    *,
    sync_progress: bool = True,
) -> tuple[int, int, int]:
    """
    Prune invalid POS and dedupe senses (lemma + word_type + meaning).
    Returns (rows_before, pos_removed, dupes_removed).
    """
    rows = read_output_rows(output)
    before = len(rows)
    kept, pos_dropped = filter_rows_to_allowed_pos(rows, allowed_index)
    kept, dupes_removed = dedupe_sense_rows(kept)
    if pos_dropped or dupes_removed:
        write_sorted_output(output, kept)
    elif sync_progress:
        kept = read_output_rows(output)
    if sync_progress:
        lemmas = sorted({normalize_lemma(r.lemma).lower() for r in kept if r.lemma.strip()})
        progress_file.write_text("\n".join(lemmas) + ("\n" if lemmas else ""), encoding="utf-8")
    return before, len(pos_dropped), dupes_removed


def prune_invalid_pos_rows(
    output: Path,
    progress_file: Path,
    allowed_index: dict[str, set[str]],
    *,
    sync_progress: bool = True,
) -> tuple[int, int]:
    """Backward-compatible wrapper. Returns (rows_before, pos_removed + dupes_removed)."""
    before, pos_removed, dupes_removed = clean_output_rows(
        output, progress_file, allowed_index, sync_progress=sync_progress
    )
    return before, pos_removed + dupes_removed


def progress_path_for(output: Path) -> Path:
    return output.with_suffix(output.suffix + ".progress")


def _print_report(stats: RunStats, *, output: Path) -> None:
    status = "interrupted" if stats.interrupted else "complete"
    print(
        f"\n========== generate_word_meanings ({status}) ==========\n"
        f"Batches OK: {stats.batches_ok}  failed: {stats.batches_failed}\n"
        f"Lemmas completed this run: {stats.lemmas_done}\n"
        f"Senses written this run: {stats.rows_written}\n"
        f"Output: {output}\n"
        f"Tokens — prompt: {stats.total_prompt_tokens:,}  "
        f"output: {stats.total_output_tokens:,}  "
        f"cache read: {stats.total_cached_tokens:,}\n"
        f"Estimated cost (USD): ${stats.total_cost_usd:.6f}\n"
        "=======================================================\n",
        flush=True,
    )


def run(args: argparse.Namespace) -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    source = Path(args.input)
    output = Path(args.output)
    progress_file = progress_path_for(output)

    if not source.is_file():
        print(f"Input not found: {source}", file=sys.stderr)
        return 1

    if args.overwrite and not args.confirm_delete:
        print(
            "Refusing --overwrite without --confirm-delete "
            "(your output file will not be deleted).",
            file=sys.stderr,
        )
        return 1

    allowed_pos_index = load_allowed_pos_index(source)

    if args.prune_only:
        if not output.is_file():
            print(f"No output file to prune: {output}", file=sys.stderr)
            return 1
        before, pos_removed, dupes_removed = clean_output_rows(
            output, progress_file, allowed_pos_index, sync_progress=True
        )
        print(f"Rows before: {before}", flush=True)
        print(f"Removed {pos_removed} row(s) with POS not in words.txt", flush=True)
        print(f"Removed {dupes_removed} duplicate sense row(s)", flush=True)
        if pos_removed or dupes_removed:
            print(f"Updated {output} and {progress_file}", flush=True)
        else:
            print("No changes; progress synced to output lemmas.", flush=True)
        return 0

    all_items = load_lemma_items(source)

    if args.overwrite:
        for p in (output, progress_file):
            if p.exists():
                bak = backup_file(p)
                if bak:
                    print(f"Backed up {p.name} -> {bak.name}", flush=True)
                p.unlink()
        print(f"Cleared {output} and {progress_file}", flush=True)
    if args.limit is not None:
        all_items = all_items[: args.limit]

    collapsed = rewrite_progress_normalized(progress_file)
    if collapsed:
        print(f"Normalized progress file ({collapsed} duplicate key(s) removed)", flush=True)

    done = load_progress(progress_file)
    pending = [item for item in all_items if item.lemma.lower() not in done]
    batches = chunk_batches(pending, args.batch_size)

    print(
        f"Input: {source} ({len(all_items)} lemmas, {len(pending)} pending, "
        f"{len(batches)} batch(es) of up to {args.batch_size})",
        flush=True,
    )
    print(f"Output: {output}", flush=True)
    model = args.model or settings.gemini_model
    thinking_level = resolve_thinking_level(model, args.thinking_level)
    print(f"Model: {model}", flush=True)
    if thinking_level:
        print(f"Thinking level: {thinking_level} (Gemini 3+)", flush=True)
    if not settings.google_gemini_api_key:
        print("GOOGLE_GEMINI_API_KEY is not set (see api/.env)", file=sys.stderr)
        return 1

    stats = RunStats()
    existing_rows = read_output_rows(output) if output.is_file() else []
    if existing_rows:
        before, pos_removed, dupes_removed = clean_output_rows(
            output,
            progress_file,
            allowed_pos_index,
            sync_progress=False,
        )
        existing_rows = read_output_rows(output)
        if pos_removed or dupes_removed:
            print(
                f"Cleaned output: {before} -> {len(existing_rows)} rows "
                f"(-{pos_removed} invalid POS, -{dupes_removed} duplicates)",
                flush=True,
            )

    def _handle_interrupt(_signum: int, _frame: object) -> None:
        stats.interrupted = True
        raise KeyboardInterrupt

    previous_handler = signal.signal(signal.SIGINT, _handle_interrupt)

    def process_batch(batch: list[LemmaBatchItem], batch_label: str) -> None:
        """Call Gemini for one batch; on truncation/parse failure, halve and retry."""
        nonlocal existing_rows
        if stats.interrupted or not batch:
            return
        lemmas = [b.lemma for b in batch]
        print(f"Batch {batch_label}: {', '.join(lemmas)}", flush=True)
        prompt = build_user_prompt(batch)
        try:
            llm_data, usage = call_gemini_api(
                prompt,
                system_instruction=_SYSTEM_INSTRUCTION,
                model_name=args.model,
                max_output_tokens=_MAX_OUTPUT_TOKENS,
                response_mime_type_json=True,
                temperature=0.0,
                timeout_seconds=_REQUEST_TIMEOUT,
                log_context=f"word_meanings {batch_label}",
                thinking_level=thinking_level,
            )
            new_rows = parse_llm_rows(batch, llm_data)
        except (ValueError, Exception) as exc:
            if len(batch) > 1:
                mid = len(batch) // 2
                logger.warning(
                    "Batch %s failed (%s); splitting into %d + %d lemma(s)",
                    batch_label,
                    exc,
                    mid,
                    len(batch) - mid,
                )
                process_batch(batch[:mid], f"{batch_label}a")
                process_batch(batch[mid:], f"{batch_label}b")
                return
            logger.error("Gemini failed for single lemma %r: %s", lemmas[0], exc)
            stats.batches_failed += 1
            return

        stats.add_usage(usage)
        stats.batches_ok += 1
        stats.lemmas_done += len(batch)
        new_rows, rejected = filter_rows_to_allowed_pos(new_rows, allowed_pos_index)
        if rejected:
            logger.error(
                "Dropped %d sense(s) with disallowed POS: %s",
                len(rejected),
                [(r.lemma, r.word_type) for r in rejected],
            )
        existing_keys = {sense_dedup_key(r) for r in existing_rows}
        new_rows = [r for r in new_rows if sense_dedup_key(r) not in existing_keys]
        stats.rows_written += len(new_rows)
        existing_rows.extend(new_rows)
        existing_rows, _ = filter_rows_to_allowed_pos(existing_rows, allowed_pos_index)
        append_progress(progress_file, lemmas)
        write_sorted_output(output, existing_rows)
        cached = int(usage.get("cached_content_token_count", 0) or 0)
        print(
            f"  +{len(new_rows)} sense(s); cache_read_tokens={cached:,} "
            f"cost=${float(usage.get('cost_usd', 0) or 0):.6f}",
            flush=True,
        )

    try:
        for batch_idx, batch in enumerate(batches, 1):
            if stats.interrupted:
                break
            process_batch(batch, f"{batch_idx}/{len(batches)}")
    except KeyboardInterrupt:
        stats.interrupted = True
        print("\nInterrupted — progress saved; re-run to continue.", flush=True)
    finally:
        signal.signal(signal.SIGINT, previous_handler)
        if existing_rows:
            write_sorted_output(output, existing_rows)
        _print_report(stats, output=output)

    return 1 if stats.batches_failed and not stats.batches_ok else 0


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--input",
        type=Path,
        default=DEFAULT_INPUT,
        help=f"Oxford words.txt (default: {DEFAULT_INPUT.name})",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT,
        help=f"TSV output path (default: {DEFAULT_OUTPUT.name})",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Delete output and progress before running (requires --confirm-delete; backs up first)",
    )
    parser.add_argument(
        "--confirm-delete",
        action="store_true",
        help="Required with --overwrite to allow deleting existing output/progress",
    )
    parser.add_argument(
        "--prune-only",
        action="store_true",
        help="Dedupe senses and drop POS not in words.txt; sync progress; no API calls",
    )
    parser.add_argument(
        "--batch-size",
        type=int,
        default=_DEFAULT_BATCH_SIZE,
        help=f"Lemmas per Gemini request (default: {_DEFAULT_BATCH_SIZE})",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="Process only the first N lemmas (for testing)",
    )
    parser.add_argument(
        "--model",
        type=str,
        default=None,
        help="Gemini model id (default: settings.gemini_model)",
    )
    parser.add_argument(
        "--thinking-level",
        type=str,
        default=_DEFAULT_THINKING_LEVEL,
        help=(
            "Gemini 3+ reasoning depth: low (default), minimal, medium, high; "
            "use 'off' to omit. Ignored for 2.5 models."
        ),
    )
    args = parser.parse_args()
    if args.batch_size < 1:
        parser.error("--batch-size must be >= 1")
    raise SystemExit(run(args))


if __name__ == "__main__":
    main()
