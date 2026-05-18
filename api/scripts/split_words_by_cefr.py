#!/usr/bin/env python3
"""Split Oxford-style words.txt into one file per CEFR level.

Each part-of-speech + level pair becomes its own line, e.g.
  across prep., adv. A1  ->  across prep. A1 / across adv. A1
  address n. A1, v. B2  ->  address n. A1 / address v. B2
"""

from __future__ import annotations

import re
from collections import defaultdict
from pathlib import Path

DATA_DIR = Path(__file__).resolve().parent / "data"
SOURCE = DATA_DIR / "words.txt"

CEFR_LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
CEFR_RE = "|".join(CEFR_LEVELS)

# Known typos / line-wrap artifacts in the source list.
_LINE_FIXUPS: dict[str, str | list[str]] = {
    "number A1, adv. A2": "second det./number A1, adv. A2",
    "outside adv. A1, prep., noun.,": "outside adv. A1, prep. A1, n. A2,",
    "outside adv. A1, prep., noun., adj. A2": "outside adv. A1, prep. A1, n. A2, adj. A2",
    "seat n. A2, v. B2 number A1, adv. A2": [
        "seat n. A2, v. B2",
        "second det./number A1, adv. A2",
    ],
}

POS_WORD = (
    r"infinitive marker|modal v\.|"
    r"adj|adv|n|v|prep|conj|det|pron|exclam|noun|number|modal"
)
POS_SINGLE = rf"(?:{POS_WORD})\.?"
POS_TOKEN = rf"{POS_SINGLE}(?:\s*/\s*{POS_SINGLE})?"
POS_LIST = rf"{POS_TOKEN}(?:\s*,\s*{POS_TOKEN})*"
GROUP_RE = re.compile(rf"({POS_LIST})\s+({CEFR_RE})\b", re.IGNORECASE)
HEADWORD_RE = re.compile(rf"^(?P<head>.+?)\s+(?={POS_TOKEN})", re.IGNORECASE)
# Continuation lines start with a dotted POS (e.g. "v. A1"), not bare "number A1".
DOTTED_POS = (
    r"infinitive marker|modal v\.|"
    r"(?:adj|adv|n|v|prep|conj|det|pron|exclam|noun)\."
)
CONTINUATION_RE = re.compile(
    rf"^(?:{DOTTED_POS})(?:\s*,\s*(?:{DOTTED_POS}))*\s+({CEFR_RE})\b",
    re.IGNORECASE,
)


def apply_line_fixups(line: str) -> list[str]:
    fixed = _LINE_FIXUPS.get(line.strip(), line.strip())
    if isinstance(fixed, list):
        return fixed
    return [fixed]


def normalize_line(line: str) -> str:
    s = line.strip()
    s = re.sub(rf",\s+({CEFR_RE})\b", r" \1", s)
    s = re.sub(rf"\.({CEFR_RE})\b", r". \1", s)
    s = re.sub(rf"({POS_WORD})\.({CEFR_RE})\b", r"\1. \2", s, flags=re.IGNORECASE)
    s = s.replace("noun.", "n.")
    return s


def merge_raw_lines(lines: list[str]) -> list[str]:
    merged: list[str] = []
    buf = ""
    for raw in lines:
        for s in apply_line_fixups(raw):
            if not s:
                continue
            if buf and (buf.endswith(",") or CONTINUATION_RE.match(s)):
                buf = buf.rstrip(", ") + " " + s
                continue
            if buf:
                merged.append(buf)
            buf = s
    if buf:
        merged.append(buf)
    return merged


def expand_pos_tokens(pos_blob: str) -> list[str]:
    parts: list[str] = []
    for chunk in pos_blob.split(","):
        chunk = chunk.strip()
        if not chunk:
            continue
        if "/" in chunk:
            parts.extend(p.strip() for p in chunk.split("/") if p.strip())
        else:
            parts.append(chunk)
    normalized: list[str] = []
    for pos in parts:
        if pos == "number":
            normalized.append("number")
        elif pos.endswith("."):
            normalized.append(pos)
        elif pos in ("infinitive marker", "modal v"):
            normalized.append(pos if pos.endswith(".") else pos)
        elif re.fullmatch(POS_WORD, pos, re.IGNORECASE):
            normalized.append(f"{pos}.")
        else:
            normalized.append(pos)
    return normalized


def parse_line(line: str) -> list[tuple[str, str, str]]:
    norm = normalize_line(line)
    hm = HEADWORD_RE.match(norm)
    if not hm:
        raise ValueError(f"no headword: {line!r}")
    head = hm.group("head").strip()
    tail = norm[hm.end() :].strip()
    entries: list[tuple[str, str, str]] = []
    for pos_blob, level in GROUP_RE.findall(tail):
        for pos in expand_pos_tokens(pos_blob):
            entries.append((head, pos, level.upper()))
    if not entries:
        raise ValueError(f"no entries: {line!r}")
    return entries


def format_entry(head: str, pos: str, level: str) -> str:
    return f"{head} {pos} {level}"


def load_cefr_index(source: Path | None = None) -> dict[tuple[str, str], str]:
    """Map (headword lower, POS tag) -> CEFR level from words.txt."""
    path = source or SOURCE
    index: dict[tuple[str, str], str] = {}
    for raw in merge_raw_lines(path.read_text().splitlines()):
        for head, pos, level in parse_line(raw):
            index[(head.lower(), pos.lower())] = level.upper()
    return index


def main() -> None:
    raw_lines = SOURCE.read_text().splitlines()
    merged = merge_raw_lines(raw_lines)
    by_level: dict[str, list[str]] = {lv: [] for lv in CEFR_LEVELS}
    errors: list[tuple[int, str, str]] = []

    for i, raw in enumerate(merged, 1):
        try:
            for head, pos, level in parse_line(raw):
                by_level[level].append(format_entry(head, pos, level))
        except ValueError as exc:
            errors.append((i, raw, str(exc)))

    if errors:
        for lineno, raw, msg in errors:
            print(f"line {lineno}: {msg}: {raw!r}")
        raise SystemExit(1)

    for level in CEFR_LEVELS:
        out = DATA_DIR / f"words_{level}.txt"
        rows = by_level[level]
        out.write_text("\n".join(rows) + ("\n" if rows else ""))
        print(f"{out.name}: {len(rows)} lines")


if __name__ == "__main__":
    main()
