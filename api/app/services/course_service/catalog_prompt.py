"""The course catalog prompt (one call per CEFR level, then "write N more" until the level has its
100), the check of what comes back, and where the added cards go in the path."""
from __future__ import annotations

import re

from app.llm_config import load_config

LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
# Every level is a pack of exactly this many cards (the packs that are sold), never more or fewer.
LEVEL_SIZE = 100
LEVEL_COUNTS = dict.fromkeys(LEVELS, LEVEL_SIZE)
# How much reviewing a card's bit needs (TheoryCard.repetition).
REPETITIONS = ("once", "drill")

_CATALOG = load_config("theory_catalog")


def build_course_catalog_prompt(
    *,
    native_name: str,
    learning_name: str,
    level: str,
    count: int,
    earlier_names: list[str],
    level_names: list[str] | None = None,
    symbol_decks: list[str] | None = None,
) -> str:
    """The level's prompt: all ``count`` cards; with ``level_names`` (the level's cards so far, in
    order) the cards it still lacks, each with ``after``, its place in the path. ``symbol_decks``:
    the names of the learning language's symbol decks, whose symbols the course then leaves alone."""
    rules = _CATALOG["levels"][level]
    have = len(level_names or [])
    topup = bool(level_names)
    text = (
        _CATALOG["prompt"].replace("{level_rules}", rules)
        .replace("{task}", _CATALOG["topup"] if topup else _CATALOG["task"])
        .replace("{after_rule}", "\n" + _CATALOG["after"] if topup else "")
        .replace("{after_field}", '"after":"...",' if topup else "")
        .replace("{symbols}", _CATALOG["symbols"] if symbol_decks else _CATALOG["no_symbols"])
    )
    values = {
        "{decks}": ", ".join(symbol_decks or []),
        "{earlier_names}": ", ".join(earlier_names) if earlier_names else _CATALOG["no_earlier"],
        "{level_names}": ", ".join(level_names or []),
        "{learning_name}": learning_name,
        "{native_name}": native_name,
        "{level}": level,
        "{count}": str(count),
        "{have}": str(have),
        "{missing}": str(count - have),
    }
    for token, value in values.items():
        text = text.replace(token, value)
    return text


_CATEGORY_ALIASES = {
    "lexicon": "lexicon_semantics",
    "lexicon-semantics": "lexicon_semantics",
    "lexicon_sementics": "lexicon_semantics",
    "orto": "orthography",
    "ortography": "orthography",
    "morfology": "morphology",
    "phono": "phonology",
    "morpho": "morphology",
}
# Category must start with a letter; later segments may start with a digit
# (e.g. lexicon_semantics.numbers.1_to_10).
_NAME_RE = re.compile(r"^[a-z][a-z0-9_-]*(?:\.[a-z0-9][a-z0-9_-]*){1,3}$")


def _normalize_name(raw: str) -> str:
    name = raw.strip().lower().replace(" ", "_")
    parts = [p for p in name.split(".") if p]
    if not parts:
        return name
    parts[0] = _CATEGORY_ALIASES.get(parts[0], parts[0])
    return ".".join(parts)


def features_from_llm_payload(data: object) -> list[dict[str, str]]:
    """Accept ``{features: [...]}``, a name→payload mapping, or a raw list."""
    if isinstance(data, dict) and "features" in data:
        inner = data["features"]
        if isinstance(inner, list):
            return [item for item in inner if isinstance(item, dict)]
        if isinstance(inner, dict):
            data = inner
        else:
            raise ValueError("LLM features must be a list or mapping")
    if isinstance(data, list):
        return [item for item in data if isinstance(item, dict)]
    if isinstance(data, dict):
        out: list[dict[str, str]] = []
        for name, payload in data.items():
            if name == "features":
                continue
            if not isinstance(payload, dict):
                continue
            row = dict(payload)
            row.setdefault("name", str(name))
            out.append(row)
        if out:
            return out
    raise ValueError("LLM output must be a feature list or name mapping")


def repetition_of(raw: object) -> str | None:
    """The answer's ``repetition`` when it is one of ``REPETITIONS``, else None (not judged)."""
    value = str(raw or "").strip().lower()
    return value if value in REPETITIONS else None


def level_entries(
    features: list[dict], *, level: str, taken: set[str]
) -> tuple[list[tuple[str, str, str, str, str, str | None]], list[str]]:
    """(name, description, example, cefr, after, repetition) of the valid features, in order and
    cefr forced to ``level``; and why the others were skipped. ``after`` is "" when the answer gave
    none; ``repetition`` None when it gave none of ``REPETITIONS``."""
    seen = set(taken)
    rows: list[tuple[str, str, str, str, str, str | None]] = []
    skipped: list[str] = []
    for item in features:
        name = _normalize_name(str(item.get("name") or ""))
        description = str(item.get("description") or "").strip()
        example = str(item.get("example") or "").strip()
        after = _normalize_name(str(item.get("after") or ""))
        if not name or not _NAME_RE.match(name):
            skipped.append(f"invalid name {name!r}")
        elif name in seen:
            skipped.append(f"duplicate name {name!r}")
        elif not description or not example:
            skipped.append(f"{name!r} has an empty description or example")
        else:
            seen.add(name)
            rows.append((name, description, example, level, after, repetition_of(item.get("repetition"))))
    return rows, skipped


def place_after(names: list[str], added: list[tuple[str, str]]) -> list[str]:
    """``names`` with the ``added`` (name, after) put in: each right after the card it names (after
    the cards added there before it), "" first in the list; one whose ``after`` is unknown, or that
    would loop, at the end."""
    known = set(names) | {name for name, _after in added}
    children: dict[str, list[str]] = {}
    tail: list[str] = []
    for name, after in added:
        if after == "" or after in known and after != name:
            children.setdefault(after, []).append(name)
        else:
            tail.append(name)
    out: list[str] = []
    done: set[str] = set()

    def emit(name: str) -> None:
        stack = [name]
        while stack:
            current = stack.pop()
            if current in done:
                continue
            done.add(current)
            out.append(current)
            stack.extend(reversed(children.get(current, [])))

    for name in children.get("", []):
        emit(name)
    for name in names:
        emit(name)
    for name, _after in added:  # a loop of new cards that never reach the list
        if name not in done:
            tail.append(name)
    for name in tail:
        emit(name)
    return out
