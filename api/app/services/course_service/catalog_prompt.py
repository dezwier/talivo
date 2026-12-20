"""The course catalog prompt (one call per CEFR level, then "write N more" until the level has its
100), the check of what comes back, and where the added cards go in the path."""
from __future__ import annotations

import re

LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
# Every level is a pack of exactly this many cards (the packs that are sold), never more or fewer.
LEVEL_SIZE = 100
LEVEL_COUNTS = dict.fromkeys(LEVELS, LEVEL_SIZE)
# How much reviewing a card's bit needs (TheoryCard.repetition).
REPETITIONS = ("once", "drill")
# The rule both the catalog prompt and the repetition job (course_service/repetition.py) judge by.
REPETITION_RULE = """  "drill" for a core rule the learner must apply without thinking, in nearly every sentence, and
  that speakers of {native_name} get wrong (a case ending, a verb ending, agreement, word order);
  it takes practice. "once" for a bit that is understood and remembered from one card (a letter or
  sound, a fixed phrase, a fact about the language, a rare form). Most cards are "once"."""

_PROMPT = """You are planning part of a {learning_name} course for speakers of {native_name}, in a language-learning
app. The course is a deck of theory cards, and you plan its {level} cards now.

A theory card teaches one atomic bit: one fact, one form, or one contrast that a learner can state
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

{task}

Each card:
- name: category.topic.point, 2-4 lowercase ASCII snake_case segments, unique in the whole course.
  category is one of: introduction, phonology, orthography, morphology, syntax, lexicon_semantics,
  pragmatics, discourse. Cards on one topic share their first two segments
  (morphology.article.definite_il, morphology.article.definite_lo).
- cefr: {level}.
- description: IN {native_name}, at most 160 characters: exactly which form or rule the card teaches
  (the card writer gets only this), about {learning_name}.
- example: one short natural {learning_name} sentence, at most 45 characters, that shows the point.
- repetition: how much reviewing the bit needs, judged against the whole course:
{repetition_rule}{after_rule}

Return ONLY JSON (no markdown, no fences, no commentary):
{"features":[{"name":"morphology.article.definite_lo",{after_field}"cefr":"{level}","description":"...","example":"...","repetition":"once"}]}"""

_TASK = """Write exactly {count} cards for {level}: the level is a pack of exactly {count}, no more, no fewer.
When the bits of {level} run out, split topics finer (one person, one gender, one use per card) or add
cards on usage, register and common mistakes at {level}; when there are more, keep the {count} the
learner needs most."""

_TOPUP_TASK = """{level} already has these {have} cards, in path order:
{level_names}

Write exactly {missing} MORE {level} cards, so that {level} has exactly {count}: bits of {level} the list
above lacks (or splits of its broad cards into finer ones), none of them a card above or an earlier
card."""

_AFTER_RULE = """
- after: the name of the card this one follows in the {level} path: one of the {level} cards above or
  another new card, or "" to put it first in {level}."""

_A1_RULES = (
    "Open with 3-5 introduction cards (names starting with introduction.),\n"
    "each one fact about {learning_name} a question can test (its family, its script, that nouns have a\n"
    "gender, what is easy or hard for speakers of {native_name}), not an overview. Then sounds and script\n"
    "if {learning_name} needs them."
)
_C2_RULES = "C2 is literary register, rare constructions and fine nuance."
_NO_EARLIER = "none: this is the first level"


def build_course_catalog_prompt(
    *,
    native_name: str,
    learning_name: str,
    level: str,
    count: int,
    earlier_names: list[str],
    level_names: list[str] | None = None,
) -> str:
    """The level's prompt: all ``count`` cards; with ``level_names`` (the level's cards so far, in
    order) the cards it still lacks, each with ``after``, its place in the path."""
    rules = {"A1": _A1_RULES, "C2": _C2_RULES}.get(level, "")
    have = len(level_names or [])
    topup = bool(level_names)
    text = (
        _PROMPT.replace("{level_rules}", rules)
        .replace("{task}", _TOPUP_TASK if topup else _TASK)
        .replace("{after_rule}", _AFTER_RULE if topup else "")
        .replace("{after_field}", '"after":"...",' if topup else "")
        .replace("{repetition_rule}", REPETITION_RULE)
    )
    values = {
        "{earlier_names}": ", ".join(earlier_names) if earlier_names else _NO_EARLIER,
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
