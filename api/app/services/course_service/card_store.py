"""
Store a made theory card; the old questions are retired, never deleted.
"""
from datetime import datetime
from typing import Any

from sqlmodel import Session, select

from app.models.models import TheoryCard, TheoryQuestion
from app.services.course_service.card_validate import ValidCard

_PAYLOAD_KEYS = ("choices", "correct_id", "pairs", "tokens", "correct", "sentence")


def payload_from_question(item: dict[str, Any]) -> dict[str, Any]:
    """A question's type-specific fields, as theory_question.payload holds them."""
    return {key: item[key] for key in _PAYLOAD_KEYS if key in item}


def store_card(session: Session, card: TheoryCard, valid: ValidCard, *, llm_model: str) -> None:
    """Set the card's content (a new ``visual`` drops its image) and its new question bank."""
    now = datetime.utcnow()
    old_visual = (card.content or {}).get("visual")
    if old_visual != valid.content.visual:
        card.image_path = None
        card.image_mtime = None
        card.image_model = None
    card.content = valid.content.model_dump()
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
