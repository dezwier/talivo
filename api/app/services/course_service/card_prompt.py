"""
The card prompts: one theory card (front, examples and question bank) for a native-learning
pair, or several cards of one pair and level in one call (the shared part once, a reply keyed by
step).

``{name}`` tokens are filled by name (never ``str.format``: the texts contain JSON braces).
"""
import json
import re
from typing import Any, Optional

from sqlmodel import Session, select

from app.llm_config import load_config
from app.models.theory_card import TheoryCard
from app.services.course_service.naming import card_topic
from app.services.course_service.readings import reading_standard

_CARD = load_config("theory_cards")
SAMPLE_CARD = _CARD["sample"]
CARD_PROMPT = _CARD["rules"] + "\n\n" + _CARD["single"]
BATCH_PROMPT = _CARD["rules"] + "\n\n" + _CARD["batch"]
_ENTRY = _CARD["entry"]
_READINGS = _CARD["readings"]
_RETRY = _CARD["retry"]
_SAME_TOPIC = 3
_TOKEN = re.compile(
    r"\{(sample|native_name|learning_name|name|cefr|step|scope|example|before|after|words|count|entries)\}"
)


def _rules(reading_language: Optional[str]) -> str:
    """The rules; with ``reading_language`` (a pair whose cards the model writes readings for,
    ``readings.asked_language``) also how each text of that language is read in Latin letters."""
    if not reading_language:
        return _CARD["rules"]
    return _CARD["rules"] + "\n\n" + _READINGS.replace("{standard}", reading_standard(reading_language))


def card_prompt(reading_language: Optional[str] = None) -> str:
    return _rules(reading_language) + "\n\n" + _CARD["single"]


def batch_prompt(reading_language: Optional[str] = None) -> str:
    return _rules(reading_language) + "\n\n" + _CARD["batch"]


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
    return json.dumps(SAMPLE_CARD, ensure_ascii=False)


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
    reading_language: Optional[str] = None,
) -> str:
    values = {
        "sample": _sample(),
        "native_name": native_name,
        "learning_name": learning_name,
        "words": ", ".join(words) or "none",
        **_card_values(card, neighbours),
    }
    return _fill(card_prompt(reading_language), values)


def build_theory_batch_prompt(
    *,
    cards: list[tuple[TheoryCard, CardNeighbours]],
    words: list[str],
    native_name: str,
    learning_name: str,
    reading_language: Optional[str] = None,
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
    return _fill(batch_prompt(reading_language), values)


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
