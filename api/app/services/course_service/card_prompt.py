"""
The card prompts: one theory card (front, examples, visual and question bank) for a native-learning
pair, or several cards of one pair and level in one call (the shared part once, a reply keyed by
step).

``{name}`` tokens are filled by name (never ``str.format``: the texts contain JSON braces).
"""
import json
import re
from typing import Any, Optional

from sqlmodel import Session, select

from app.models.theory_card import TheoryCard
from app.services.course_service.naming import card_topic

SAMPLE_CARD = {
    "title": "il, lo or l' before a noun",
    "key": "il · lo · l'",
    "rule": "Masculine \"the\" is `il` before most consonants. It is `lo` before s + consonant, z, gn or ps, "
            "and `l'` before a vowel. The sound that starts the next word decides, not its meaning.",
    "table": {
        "header": ["Article", "Before", "Example"],
        "rows": [
            ["il", "consonant", "il libro"],
            ["lo", "s+cons., z, gn", "lo zaino"],
            ["l'", "vowel", "l'amico"],
        ],
    },
    "examples": [
        {"text": "Il libro è sul tavolo.", "translation": "The book is on the table."},
        {"text": "Lo zaino di Marco è pesante.", "translation": "Marco's backpack is heavy."},
        {"text": "L'amico di Luca arriva oggi.", "translation": "Luca's friend arrives today."},
    ],
    "audio": False,
    "words": ["libro", "tavolo", "zaino", "pesante", "amico", "arrivare", "oggi"],
    "visual": "A schoolboy on a park bench opens his backpack and takes out a book, while a friend walks up and waves.",
    "questions": [
        {
            "id": "zaino-article",
            "type": "mcq",
            "kind": "theory",
            "prompt": "Which article goes before `zaino`?",
            "explain": "`zaino` starts with z, which takes `lo`.",
            "choices": [
                {"id": "a", "text": "il"},
                {"id": "b", "text": "lo"},
                {"id": "c", "text": "l'"},
                {"id": "d", "text": "la"},
            ],
            "correct_id": "b",
        },
        {
            "id": "studente-close",
            "type": "close",
            "kind": "practice",
            "prompt": "Fill in \"the\" (masculine).",
            "explain": "s + consonant takes `lo`.",
            "sentence": "___ studente legge.",
            "correct": "Lo",
        },
        {
            "id": "amico-correct",
            "type": "mcq",
            "kind": "practice",
            "prompt": "Which is correct?",
            "explain": "Before a vowel, `il` becomes `l'`.",
            "choices": [
                {"id": "a", "text": "il amico"},
                {"id": "b", "text": "lo amico"},
                {"id": "c", "text": "l'amico"},
                {"id": "d", "text": "la amico"},
            ],
            "correct_id": "c",
        },
    ],
}

_RULES = """You write theory cards for a language-learning app. A theory card teaches one atomic bit of a
language: one fact, one form, or one contrast. Learners review it for weeks: the front shows a photo,
the key form in big type, the rule and, on most cards, a table; the back shows the examples
and asks one question from the card's question bank, a different one each time. Every limit below is hard: a card over a
limit is rejected and you are asked again.

N is the learner's language, T the language they learn. Wrap every T word, form or phrase in single
backticks in N text (example: `lo`), except in the title and the key; never mark T with italics or
quotes.

FRONT
- "title": in N, at most 32 characters (about 5 words), plain text: no backticks in the title (T
  forms in it stay bare). It names the bit: "lo before s + consonant".
- "key": the T form or forms at a glance, at most 18 characters, shown big: "lo", "č = ch",
  "esu · esi · yra". Bare T forms (no backticks), with a short "=" or " · " between them at most.
  Count the separators too: for a paradigm too long for 18 characters, give its first forms or its
  endings ("dirbu · dirbi", "-u · -i · -a"); the table shows the rest. Table cells are short forms
  or words (at most 16 characters each, backticks not counted), never whole sentences.
- "rule": in N, at most 260 characters and aim for 160 to 240: 2 or 3 full sentences (one sentence,
  or two short ones, is too little): first what to do or how it works, then when, then the contrast,
  the exception or a tip that helps to remember it. Say what to do, not
  what the topic is: "Use `lo`, not `il`, before s + consonant." is a right first sentence; "This
  card is about articles." is wrong.
- "table": {"header": 2 or 3 cells, "rows": 2 to 4 rows of as many cells}; every cell at most 16
  characters. Most cards have one: the forms side by side (a form and when it is used), or 2 to 4
  T words that follow the rule with their meaning or how they sound (for a sound: words with it).
  Every row teaches something; never capital against lower case, never a row that only repeats the
  key. Null only when nothing fits (a greeting, a single fixed phrase).
- The front's text (title, key, rule and the table's cells) is at most 480 characters together.

BACK
- "examples": 2 or 3 (3 when the rule allows) of {"text": a T sentence of at most 60 characters,
  "translation": its N translation, at most 70 characters}: the rule in use, each showing it a
  little differently.
- Build the examples and the table's forms from WORDS YOU KNOW (below) where the rule allows; other
  words only when the rule needs them.
- "audio": true when the card is about sounds (pronunciation, stress, intonation): the app reads its
  examples aloud. Otherwise false.
- "words": the T words the card uses, in dictionary form.
- "visual": in English, at most 200 characters: the photo on the front. A concrete scene a camera can
  take, showing the situation of the first example, or a moment where the rule is used: people,
  objects, places, actions. No text, letters, signs, labels, speech bubbles, diagrams or symbols, and
  nothing abstract.

QUESTIONS (one at a time on the back)
- "questions": as many distinct questions as this bit supports: 3 for a single fact, up to 12 for a
  contrast with several forms. Never two questions on the same claim in other words.
- Each question stands alone: the rule is on the other side of the card, out of sight.
- Prompts and explanations in N. "explain" is one sentence, at most 120 characters, saying why the
  answer is right.
- Keep prompts at most 70 characters and multiple-choice options at most 24 where you can: those
  questions can be printed on the card's back.
- Types:
  - "mcq": 4 "choices" [{"id", "text"}] and one "correct_id". For contrasts, the correct form, the
    correct sentence, error spotting.
  - "close": one T "sentence" with exactly one ___ and the one "correct" fill-in. For producing a
    form in a new example. Always "practice".
  - "match": 3 or 4 "pairs" [{"left": a T form, "right": its N use or gloss}]. For forms and uses.
  - "order": 3 to 6 "tokens" and "correct" (the same tokens in the right order). Only for word order,
    and only when one order is right.
  Every question has "id" (a short slug, unique in the card), "type", "kind", "prompt", "explain".
- Kinds: "theory" recalls the rule itself (which form, when X and not Y; no new sentence to produce);
  "practice" applies it in a new example (fill in, pick the correct sentence, spot the error, put in
  order). At least one theory question; practice in the majority when the rule can be applied.
- Fair: exactly one right answer, which a learner who knows this card's rule gets right. Wrong
  choices are mistakes a speaker of N would plausibly make (a wrong ending, N word order, a false
  friend), of similar length, never absurd, never "all/none of the above". In "close", only one word
  or form fits, and the prompt says what to fill in and gives the base word when it must be
  inflected. Vocabulary from WORDS YOU KNOW where you can; only forms you are sure are correct."""

CARD_PROMPT = _RULES + """

Return ONLY JSON (no markdown, no fences, no commentary), in the shape of this sample, a card for
English speakers learning Italian. Write yours for the pair below; its size is the size to aim for.
{sample}

THE CARD TO WRITE
Pair: N = {native_name}; T = {learning_name}.
Card: {name}, level {cefr}, step {step} of the course.
What it teaches: {scope}
Its example: {example}
Cards before it on this topic (the learner knows them; do not repeat them): {before}
Cards after it on this topic (leave these to their own cards): {after}
WORDS YOU KNOW ({cefr} and below): {words}"""

BATCH_PROMPT = _RULES + """

You write {count} cards now, one for each entry under THE CARDS TO WRITE. Each card follows every
rule above on its own: its own key, rule, table, examples, visual and questions.

Return ONLY one JSON object (no markdown, no fences, no commentary) keyed by each card's step, as a
string: {"<step>": <card>, ...}, one card for every step below and no other key. Each card in the
shape of this sample, a card for English speakers learning Italian; its size is the size to aim for,
per card.
{sample}

THE CARDS TO WRITE
Pair: N = {native_name}; T = {learning_name}. Level {cefr}.
WORDS YOU KNOW ({cefr} and below): {words}

{entries}"""

_ENTRY = """Step {step}: {name}
What it teaches: {scope}
Its example: {example}
Cards before it on this topic (the learner knows them; do not repeat them): {before}
Cards after it on this topic (leave these to their own cards): {after}"""

_RETRY = "Write the whole card again, as JSON in the same shape, within every limit."
_SAME_TOPIC = 3
_TOKEN = re.compile(
    r"\{(sample|native_name|learning_name|name|cefr|step|scope|example|before|after|words|count|entries)\}"
)


class CardNeighbours:
    """Cards the prompt names so the writer neither repeats nor steals them."""

    def __init__(self, before: list[TheoryCard], after: list[TheoryCard]):
        self.before = before
        self.after = after


def card_neighbours(session: Session, card: TheoryCard) -> CardNeighbours:
    """Up to 3 cards of the same topic on each side of the card in its generation, plus the
    direct previous and next step; each side in course order."""
    rows = session.exec(
        select(TheoryCard).where(
            TheoryCard.native_language_code == card.native_language_code,
            TheoryCard.learning_language_code == card.learning_language_code,
            TheoryCard.generation == card.generation,
            TheoryCard.id != card.id,
        ).order_by(TheoryCard.step)
    ).all()
    topic = card_topic(card.name)
    same = [r for r in rows if card_topic(r.name) == topic]
    before = [r for r in same if r.step < card.step][-_SAME_TOPIC:]
    after = [r for r in same if r.step > card.step][:_SAME_TOPIC]
    previous = max((r for r in rows if r.step < card.step), key=lambda r: r.step, default=None)
    following = min((r for r in rows if r.step > card.step), key=lambda r: r.step, default=None)
    if previous is not None and previous not in before:
        before = sorted([previous] + before, key=lambda r: r.step)
    if following is not None and following not in after:
        after = sorted(after + [following], key=lambda r: r.step)
    return CardNeighbours(before=before, after=after)


def _listed(cards: list[TheoryCard]) -> str:
    return "; ".join(f"{c.name}: {c.scope}" for c in cards) or "none"


def _fill(template: str, values: dict[str, str]) -> str:
    return _TOKEN.sub(lambda m: values[m.group(1)], template)


def _sample() -> str:
    return json.dumps(SAMPLE_CARD, ensure_ascii=False, indent=1)


def _card_values(card: TheoryCard, neighbours: CardNeighbours) -> dict[str, str]:
    return {
        "name": card.name,
        "cefr": card.cefr,
        "step": str(card.step),
        "scope": card.scope,
        "example": card.example,
        "before": _listed(neighbours.before),
        "after": _listed(neighbours.after),
    }


def build_theory_card_prompt(
    *,
    card: TheoryCard,
    neighbours: CardNeighbours,
    words: list[str],
    native_name: str,
    learning_name: str,
) -> str:
    values = {
        "sample": _sample(),
        "native_name": native_name,
        "learning_name": learning_name,
        "words": ", ".join(words) or "none",
        **_card_values(card, neighbours),
    }
    return _fill(CARD_PROMPT, values)


def build_theory_batch_prompt(
    *,
    cards: list[tuple[TheoryCard, CardNeighbours]],
    words: list[str],
    native_name: str,
    learning_name: str,
) -> str:
    """Several cards of one pair and level: the rules, sample and words once, then each entry."""
    entries = "\n\n".join(_fill(_ENTRY, _card_values(card, near)) for card, near in cards)
    values = {
        "sample": _sample(),
        "native_name": native_name,
        "learning_name": learning_name,
        "cefr": cards[0][0].cefr,
        "words": ", ".join(words) or "none",
        "count": str(len(cards)),
        "entries": entries,
    }
    return _fill(BATCH_PROMPT, values)


_STEP_KEY = re.compile(r"(?i)^\s*(?:step[\s_:-]*)?(\d+)\s*$")


def _step_of(key: object) -> Optional[int]:
    match = _STEP_KEY.match(str(key))
    return int(match.group(1)) if match else None


def _cut(key: object, most: int = 30) -> str:
    text = str(key)
    return text if len(text) <= most else text[:most] + "..."


def _key_shape(key: object, value: object) -> str:
    if isinstance(value, list):
        return f"{_cut(key)} (list of {len(value)})"
    if isinstance(value, dict) and _step_of(key) is None:  # a wrapper, not a card under its step
        return f"{_cut(key)} (object of {len(value)} keys)"
    return _cut(key)


def reply_shape(reply: object) -> str:
    """The top level of a batch reply, for the log: its type, length and first keys (each cut to
    30 characters), no content."""
    if isinstance(reply, dict):
        keys = [_key_shape(k, v) for k, v in list(reply.items())[:5]]
        more = ", ..." if len(reply) > 5 else ""
        return f"object of {len(reply)} keys: {', '.join(keys)}{more}"
    if isinstance(reply, list):
        first = reply[0] if reply else None
        if isinstance(first, dict):
            return f"list of {len(reply)}, first: object with {', '.join(_cut(k) for k in list(first)[:5])}"
        return f"list of {len(reply)}" + (f", first: {type(first).__name__}" if reply else "")
    return type(reply).__name__


def _key_step(key: object, names: dict[str, int]) -> Optional[int]:
    """The step ``key`` names: a step ("3", "step 3") or one of ``names`` (a card's bit name)."""
    step = _step_of(key)
    return step if step is not None else names.get(str(key).strip())


def _by_step(cards: list, names: dict[str, int]) -> dict[int, Any]:
    """A list of cards that carry their ``"step"`` (or ``"name"``): ``{step: card without it}``;
    others dropped."""
    out: dict[int, Any] = {}
    for card in cards:
        if not isinstance(card, dict):
            continue
        step = _key_step(card.get("step"), names)
        if step is None:
            step = names.get(str(card.get("name", "")).strip())
        if step is not None:
            out.setdefault(step, {k: v for k, v in card.items() if k not in ("step", "name")})
    return out


def split_batch_reply(reply: object, names: Optional[dict[str, int]] = None) -> dict[int, Any]:
    """``{"<step>": card, ...}`` -> ``{step: card}`` ("step 3" also names step 3, and a key in
    ``names``, a card's bit name -> its step, names that card: models key by name too); other keys
    are dropped. A reply wrapped in one outer object (``{"cards": {...}}``) is unwrapped; a list of
    cards (bare or wrapped) is read by each card's ``"step"`` or ``"name"``."""
    names = names or {}
    if isinstance(reply, dict) and len(reply) == 1:
        (key,) = reply.keys()
        if _key_step(key, names) is None and isinstance(reply[key], (dict, list)):
            reply = reply[key]
    if isinstance(reply, list):
        return _by_step(reply, names)
    if not isinstance(reply, dict):
        return {}
    out: dict[int, Any] = {}
    for key, card in reply.items():
        step = _key_step(key, names)
        if step is not None:
            out.setdefault(step, card)
    return out


def repair_suffix(problems: list[str]) -> str:
    """What a retry appends to the prompt."""
    lines = "\n".join(f"- {p}" for p in problems)
    return f"Your card was rejected:\n{lines}\n{_RETRY}"
