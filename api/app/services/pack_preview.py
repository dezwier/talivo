"""The first cards of a vocab pack with a picture: what the Premium screen shows of what comes next."""

from __future__ import annotations

from typing import NamedTuple, Optional

from sqlmodel import Session, col, select

from app.models.concept_topic import ConceptTopic
from app.models.topic import Topic
from app.services.ai_model_service import model_order
from app.services.concept_service.pack_order import pack_rank
from app.services.image_service.versions import concept_image_urls
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.pack_access import is_premium_pack, pack_code, public_packs
from app.utils.text_utils import ensure_capitalized

_LOOK_AT = 40  # cards of the pack looked at for a picture


class PreviewCard(NamedTuple):
    term: str
    translation: str
    image_url: str


def _pack_named(session: Session, code: Optional[str]) -> Optional[Topic]:
    """The pack ``A1.2``; without a code the first premium pack."""
    packs = sorted(public_packs(session), key=lambda topic: pack_rank(topic.name) or 0)
    if code is None:
        return next((topic for topic in packs if is_premium_pack(topic)), None)
    return next((topic for topic in packs if pack_code(topic.name) == code.upper()), None)


def pack_preview(
    session: Session, *, native: str, learning: str, code: Optional[str] = None, limit: int = 3
) -> tuple[Optional[str], list[PreviewCard]]:
    """The pack's code and its first cards with a picture and a word in both languages, in the
    pack's order. ``(None, [])`` without such a pack."""
    pack = _pack_named(session, code)
    if pack is None:
        return None, []
    learned = build_default_script_text_subquery([learning])
    known = build_default_script_text_subquery([native])
    rows = session.exec(
        select(ConceptTopic.concept_id, learned.c.default_text, known.c.default_text)
        .join(learned, learned.c.concept_id == col(ConceptTopic.concept_id))
        .join(known, known.c.concept_id == col(ConceptTopic.concept_id))
        .where(ConceptTopic.topic_id == pack.id)
        .order_by(
            col(ConceptTopic.position).is_(None), col(ConceptTopic.position), col(ConceptTopic.concept_id)
        )
        .limit(_LOOK_AT)
    ).all()
    images = concept_image_urls(session, [row[0] for row in rows], model_order("image"))
    cards: dict[int, PreviewCard] = {}
    for concept_id, term, translation in rows:
        if concept_id in images and concept_id not in cards:
            cards[concept_id] = PreviewCard(
                ensure_capitalized(term), ensure_capitalized(translation), images[concept_id]
            )
    return pack_code(pack.name), list(cards.values())[:limit]
