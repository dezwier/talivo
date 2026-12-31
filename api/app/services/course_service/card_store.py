"""
Store a made theory card; the old questions are retired, never deleted.
"""
from datetime import datetime
from typing import Any

from sqlmodel import Session, select

from app.llm_config.versions import card_version
from app.models.models import TheoryCard, TheoryQuestion
from app.services.course_service.card_validate import ValidCard
from app.services.course_service.readings import asked_language

_PAYLOAD_KEYS = ("choices", "correct_id", "pairs", "tokens", "correct", "sentence")


def payload_from_question(item: dict[str, Any]) -> dict[str, Any]:
    """A question's type-specific fields, as theory_question.payload holds them."""
    return {key: item[key] for key in _PAYLOAD_KEYS if key in item}


def store_card(session: Session, card: TheoryCard, valid: ValidCard, *, llm_model: str, mode: str = "single") -> None:
    """Set the card's content and its new question bank."""
    now = datetime.utcnow()
    card.content = valid.content.model_dump()
    card.card_prompt_version = card_version(
        mode, asked_language(card.native_language_code, card.learning_language_code)
    )
    card.card_llm_model = llm_model
    card.card_time_inserted = now
    session.add(card)
    for old in session.exec(
        select(TheoryQuestion).where(
            TheoryQuestion.theory_card_id == card.id, TheoryQuestion.retired_at.is_(None)
        )
    ).all():
        old.retired_at = now
        session.add(old)
    for position, q in enumerate(valid.questions):
        session.add(
            TheoryQuestion(
                theory_card_id=card.id,
                slug=q["id"],
                type=q["type"],
                kind=q["kind"],
                prompt=q["prompt"],
                explain=q.get("explain", ""),
                payload=payload_from_question(q),
                printable=bool(q.get("printable")),
                sort_order=position,
                llm_model=llm_model,
                time_inserted=now,
            )
        )
    session.flush()
