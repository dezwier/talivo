"""The course catalog prompt (one call per CEFR level) and the check of what comes back."""
from __future__ import annotations

import re

LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
LEVEL_COUNTS = {"A1": 80, "A2": 80, "B1": 80, "B2": 68, "C1": 52, "C2": 40}

_PROMPT = """You are planning part of a {learning_name} course for speakers of {native_name}, in a language-learning
app. The course is a deck of theory cards, and you plan its {level} cards now.

A theory card teaches one atomic bit: one fact, one form, or one contrast that a learner can state in
in 2–3 sentences (at most 260 characters) and show with a table of 2–4 rows and at most 3 columns,
and 2–3 example sentences, beside a photo. Learners review each card on its own for weeks, so a card
makes sense without the cards around it.

Atomic means:
- One form or one contrast per card. A paradigm becomes several cards: a tense is one card for the
  singular persons and one for the plural; a case is one card per gender or number when the endings
  differ; a rule and its exception are two cards.
- Sounds and script: one sound, one letter group, or one stress rule per card.
- Word order, questions, negation, register, politeness and common usage are bits too, not only
  morphology.
- Contrastive: what works as in {native_name} gets one short card; what is new or treacherous for
  speakers of {native_name} (false friends, a missing category, a different word order) gets its own
  cards.

Order: the list is the learning path within {level}. A card relies only on cards before it. Order by
what the learner needs next, not by category: mix nouns, verbs, word order and usage, so the learner
soon builds whole sentences. Simpler first: singular before plural, present before past, regular
before irregular.
{level_rules}

Cards before {level} (the learner knows them; do not repeat them, build on them):
{earlier_names}

Write {count} to {most} cards for {level}. Stop when {level} is covered; do not pad.

Each card:
- name: category.topic.point, 2-4 lowercase ASCII snake_case segments, unique in the whole course.
  category is one of: introduction, phonology, orthography, morphology, syntax, lexicon_semantics,
  pragmatics, discourse. Cards on one topic share their first two segments
  (morphology.article.definite_il, morphology.article.definite_lo).
- cefr: {level}.
- description: IN {native_name}, at most 160 characters: exactly which form or rule the card teaches
  (the card writer gets only this), about {learning_name}.
- example: one short natural {learning_name} sentence, at most 45 characters, that shows the point.

Return ONLY JSON (no markdown, no fences, no commentary):
{"features":[{"name":"morphology.article.definite_lo","cefr":"{level}","description":"...","example":"..."}]}"""

_A1_RULES = (
    "Open with 3-5 introduction cards (names starting with introduction.),\n"
    "each one fact about {learning_name} a question can test (its family, its script, that nouns have a\n"
    "gender, what is easy or hard for speakers of {native_name}), not an overview. Then sounds and script\n"
    "if {learning_name} needs them."
)
_C2_RULES = "C2 is literary register, rare constructions and fine nuance."
_NO_EARLIER = "none: this is the first level"


def max_count(count: int) -> int:
    """The most a level may hold: its count plus a fifth."""
    return count + count // 5


def min_count(count: int) -> int:
    """The least a level may hold: 80% of its count."""
    return int(count * 0.8)


def build_course_catalog_prompt(
    *, native_name: str, learning_name: str, level: str, count: int, earlier_names: list[str]
) -> str:
    rules = {"A1": _A1_RULES, "C2": _C2_RULES}.get(level, "")
    text = _PROMPT.replace("{level_rules}", rules)
    values = {
        "{earlier_names}": ", ".join(earlier_names) if earlier_names else _NO_EARLIER,
        "{learning_name}": learning_name,
        "{native_name}": native_name,
        "{level}": level,
        "{count}": str(count),
        "{most}": str(max_count(count)),
    }
    for token, value in values.items():
        text = text.replace(token, value)
    return text


def build_repair_prompt(prompt: str, problem: str) -> str:
    """The same level's prompt again, with what was wrong with the last answer."""
    return (
        f"{prompt}\n\nYour previous answer was rejected: {problem}\n"
        "Answer again, the whole level, and fix this."
    )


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


def level_entries(
    features: list[dict], *, level: str, count: int, taken: set[str]
) -> list[tuple[str, str, str, str]]:
    """(name, description, example, cefr) of the valid features, cefr forced to ``level``."""
    seen = set(taken)
    rows: list[tuple[str, str, str, str]] = []
    skipped: list[str] = []
    for item in features:
        name = _normalize_name(str(item.get("name") or ""))
        description = str(item.get("description") or "").strip()
        example = str(item.get("example") or "").strip()
        if not name or not _NAME_RE.match(name):
            skipped.append(f"invalid name {name!r}")
        elif name in seen:
            skipped.append(f"duplicate name {name!r}")
        elif not description or not example:
            skipped.append(f"{name!r} has an empty description or example")
        else:
            seen.add(name)
            rows.append((name, description, example, level))
    lo, hi = min_count(count), max_count(count)
    if not lo <= len(rows) <= hi:
        detail = f"; skipped {skipped[:10]}" if skipped else ""
        raise ValueError(
            f"{level}: expected {count} cards ({lo} to {hi}), got {len(rows)} valid{detail}"
        )
    return rows
