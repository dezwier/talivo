"""
Make one theory card with the LLM: one retry told the problems; nothing is stored on failure.
"""
from typing import Any

from sqlmodel import Session

from app.models.language import Language
from app.models.theory_card import TheoryCard
from app.services.ai_model_service import current_model
from app.services.course_service.card_prompt import (
    build_theory_card_prompt,
    card_neighbours,
    repair_suffix,
)
from app.services.course_service.card_store import store_card
from app.services.course_service.card_validate import validate_card_payload
from app.services.course_service.content import CardContentError
from app.services.course_service.vocabulary import level_words
from app.services.llm_service import call_llm_json

_MAX_OUTPUT_TOKENS = 8192


class CardGenerationError(Exception):
    """The model's card broke the limits twice."""

    def __init__(self, problems: list[str]):
        super().__init__("; ".join(problems))
        self.problems = problems


def _language_name(session: Session, code: str) -> str:
    language = session.get(Language, code)
    if language is None or not language.name:
        raise ValueError(f"language code {code!r} is not in the languages table")
    return str(language.name)


def _add_usage(total: dict[str, Any], usage: dict[str, Any]) -> None:
    for key, value in usage.items():
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            total[key] = total.get(key, 0) + value
        else:
            total[key] = value


def generate_card(session: Session, card: TheoryCard) -> dict:
    """Make (or make again) the card's content and question bank; returns the summed usage.

    Raises ``CardGenerationError`` before anything is stored when two answers in a row fail.
    """
    prompt = build_theory_card_prompt(
        card=card,
        neighbours=card_neighbours(session, card),
        words=level_words(session, learning_code=card.learning_language_code, cefr=card.cefr),
        native_name=_language_name(session, card.native_language_code),
        learning_name=_language_name(session, card.learning_language_code),
    )
    usage: dict[str, Any] = {}
    text = prompt
    problems: list[str] = []
    for _attempt in range(2):
        data, call_usage = call_llm_json(
            text,
            feature="theory_card",
            max_output_tokens=_MAX_OUTPUT_TOKENS,
            log_context=f"theory_card:{card.id}",
        )
        _add_usage(usage, call_usage or {})
        try:
            valid = validate_card_payload(data)
        except CardContentError as exc:
            problems = exc.problems
            text = prompt + "\n\n" + repair_suffix(problems)
            continue
        store_card(session, card, valid, llm_model=current_model("text"))
        return usage
    raise CardGenerationError(problems)
