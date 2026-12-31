"""
Make theory cards with the LLM; nothing is stored for a card that fails.

One card (``generate_card``): one retry told the problems. Several cards of one pair, generation
and level (``generate_batch``): one request for all of them, never resent; the valid cards are
stored, each card the reply broke is returned to be made alone told its problems, and each card it
left out to be made alone from scratch (``generate_card``).
"""
from dataclasses import dataclass, field
from typing import Any, Optional

from sqlmodel import Session

from app.models.theory_card import TheoryCard
from app.services.ai_model_service import current_model
from app.services.course_service.card_prompt import (
    build_theory_batch_prompt,
    build_theory_card_prompt,
    card_neighbours,
    repair_suffix,
    reply_shape,
    split_batch_reply,
)
from app.services.course_service.card_store import store_card
from app.services.course_service.card_validate import validate_card_payload
from app.services.course_service.content import CardContentError
from app.services.course_service.pairs import language_name
from app.services.course_service.readings import asked_language
from app.services.course_service.vocabulary import level_words
from app.services.llm_service import CARD_REASONING, call_llm_json

_MAX_OUTPUT_TOKENS = 8192
# A rich card is about 1.0-2.5k output tokens; reasoning comes on top.
_BATCH_OUTPUT_TOKENS_BASE = 4000
_BATCH_OUTPUT_TOKENS_PER_CARD = 3500
# A card's readings (each of its texts once more, in Latin letters), where the model writes them.
_READINGS_OUTPUT_TOKENS = 1000
# 25 cards are ~50k output tokens: several minutes, past the slow client's 10.
BATCH_TIMEOUT_S = 1800
BATCH_MAX = 25


class CardGenerationError(Exception):
    """The model's card broke the limits twice."""

    def __init__(self, problems: list[str]):
        super().__init__("; ".join(problems))
        self.problems = problems


@dataclass
class BatchResult:
    """``made``: the ids stored; ``retry``: card id -> the problems of its card in the reply (an
    empty list: the reply left it out, so it was never tried); ``usage``: the call's;
    ``reply_shape``: the reply's top level (``reply_shape``) when no card in it was usable."""
    made: list[int] = field(default_factory=list)
    retry: dict[int, list[str]] = field(default_factory=dict)
    usage: dict[str, Any] = field(default_factory=dict)
    reply_shape: str = ""


def _add_usage(total: dict[str, Any], usage: dict[str, Any]) -> None:
    for key, value in usage.items():
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            total[key] = total.get(key, 0) + value
        else:
            total[key] = value


def _words(session: Session, card: TheoryCard) -> list[str]:
    return level_words(session, learning_code=card.learning_language_code, cefr=card.cefr)


def generate_card(session: Session, card: TheoryCard, problems: Optional[list[str]] = None) -> dict:
    """Make (or make again) the card's content and question bank; returns the summed usage.

    With ``problems`` (its card in a batch reply broke them), one call told them; else two tries.
    Raises ``CardGenerationError`` before anything is stored when every try fails.
    """
    prompt = build_theory_card_prompt(
        card=card,
        neighbours=card_neighbours(session, card),
        words=_words(session, card),
        native_name=language_name(session, card.native_language_code),
        learning_name=language_name(session, card.learning_language_code),
        reading_language=(reading := asked_language(card.native_language_code, card.learning_language_code)),
    )
    usage: dict[str, Any] = {}
    text = prompt + "\n\n" + repair_suffix(problems) if problems else prompt
    problems = list(problems or [])
    for _attempt in range(1 if problems else 2):
        data, call_usage = call_llm_json(
            text,
            feature="theory_card",
            max_output_tokens=_MAX_OUTPUT_TOKENS + (_READINGS_OUTPUT_TOKENS if reading else 0),
            reasoning=CARD_REASONING,
            log_context=f"theory_card:{card.id}",
        )
        _add_usage(usage, call_usage or {})
        try:
            valid = validate_card_payload(data, reading)
        except CardContentError as exc:
            problems = exc.problems
            text = prompt + "\n\n" + repair_suffix(problems)
            continue
        store_card(session, card, valid, llm_model=current_model("text"), mode="retry" if problems else "single")
        return usage
    raise CardGenerationError(problems)


def generate_batch(session: Session, cards: list[TheoryCard]) -> BatchResult:
    """One call for ``cards`` (one pair, generation and level; at most ``BATCH_MAX``): stores each
    valid card and returns the others to be made alone. A failing call (time-out, no JSON) raises
    after one request, with nothing stored: the caller notes the cards failed."""
    if not cards or len(cards) > BATCH_MAX:
        raise ValueError(f"a batch has 1 to {BATCH_MAX} cards, not {len(cards)}")
    first = cards[0]
    keys = {(c.native_language_code, c.learning_language_code, c.generation, c.cefr) for c in cards}
    if len(keys) > 1 or len({c.step for c in cards}) < len(cards):
        raise ValueError("a batch is one pair, generation and level, each step once")
    prompt = build_theory_batch_prompt(
        cards=[(card, card_neighbours(session, card)) for card in cards],
        words=_words(session, first),
        native_name=language_name(session, first.native_language_code),
        learning_name=language_name(session, first.learning_language_code),
        reading_language=(reading := asked_language(first.native_language_code, first.learning_language_code)),
    )
    reply, call_usage = call_llm_json(
        prompt,
        feature="theory_card",
        max_output_tokens=_BATCH_OUTPUT_TOKENS_BASE
        + (_BATCH_OUTPUT_TOKENS_PER_CARD + (_READINGS_OUTPUT_TOKENS if reading else 0)) * len(cards),
        timeout_s=BATCH_TIMEOUT_S,
        once=True,
        reasoning=CARD_REASONING,
        log_context=f"theory_card_batch:{first.native_language_code}-{first.learning_language_code}"
        f":{first.cefr}:{len(cards)}",
    )
    result = BatchResult(usage=dict(call_usage or {}))
    by_step = split_batch_reply(reply, {card.name: card.step for card in cards})
    model = current_model("text")
    for card in cards:
        if card.step not in by_step:
            result.retry[card.id] = []
            continue
        try:
            valid = validate_card_payload(by_step[card.step], reading)
        except CardContentError as exc:
            result.retry[card.id] = exc.problems
            continue
        store_card(session, card, valid, llm_model=model, mode="batch")
        result.made.append(card.id)
    if not result.made:
        result.reply_shape = reply_shape(reply)
    return result
