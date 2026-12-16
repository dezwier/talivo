"""What the Course API shows: the board, one card, a review set."""
import random
from datetime import datetime
from typing import Literal, Optional

from sqlmodel import Session, select

from app.models.models import TheoryCard, TheoryQuestion, UserTheoryCard
from app.schemas.course import (
    CourseBoardResponse,
    CourseReviewRequest,
    CourseStep,
    TheoryCardResponse,
    TheoryQuestionResponse,
)
from app.services.course_service.content import parse_card_content
from app.services.course_service.image import image_url
from app.services.course_service.naming import card_category, card_topic
from app.services.course_service.pin import course_generation
from app.services.course_service.question_pick import answer_stats, pick_question


def _decks(session: Session, user_id: int, card_ids: list[int]) -> dict[int, UserTheoryCard]:
    if not card_ids:
        return {}
    rows = session.exec(
        select(UserTheoryCard).where(
            UserTheoryCard.user_id == user_id,
            UserTheoryCard.theory_card_id.in_(card_ids),  # type: ignore[attr-defined]
        )
    ).all()
    return {d.theory_card_id: d for d in rows}


def _in_deck(deck: Optional[UserTheoryCard]) -> bool:
    return deck is not None and deck.leitner_bin > 0


def _due(deck: Optional[UserTheoryCard], now: datetime) -> bool:
    return _in_deck(deck) and deck.next_review_at is not None and deck.next_review_at <= now


def _pinned_cards(session: Session, native: str, learning: str, generation: int) -> list[TheoryCard]:
    return list(
        session.exec(
            select(TheoryCard)
            .where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
            .order_by(TheoryCard.step)
        ).all()
    )


def board(session: Session, *, user_id: int, native: str, learning: str, now: datetime) -> CourseBoardResponse:
    generation = course_generation(session, user_id=user_id, native=native, learning=learning)
    steps: list[CourseStep] = []
    if generation is not None:
        cards = _pinned_cards(session, native, learning, generation)
        decks = _decks(session, user_id, [c.id for c in cards])
        for card in cards:
            deck = decks.get(card.id)
            title = parse_card_content(card.content).title if card.content else card.name.split(".")[-1]
            steps.append(
                CourseStep(
                    id=card.id, name=card.name, topic=card_topic(card.name),
                    category=card_category(card.name), cefr=card.cefr, step=card.step, title=title,
                    image_url=image_url(card), has_card=card.content is not None,
                    in_deck=_in_deck(deck), leitner_bin=deck.leitner_bin if deck else 0,
                    graduated=bool(deck and deck.graduated_at is not None), due=_due(deck, now),
                )
            )
    return CourseBoardResponse(
        native_language=native, learning_language=learning, generation=generation, steps=steps
    )


def card_response(
    session: Session, *, user_id: int, card: TheoryCard, rng: random.Random,
    deck: Optional[UserTheoryCard] = None,
) -> TheoryCardResponse:
    if deck is None:
        deck = _decks(session, user_id, [card.id]).get(card.id)
    questions = session.exec(
        select(TheoryQuestion).where(TheoryQuestion.theory_card_id == card.id).order_by(TheoryQuestion.sort_order, TheoryQuestion.id)
    ).all()
    stats, last = answer_stats(session, deck.id) if deck is not None else ({}, None)
    picked = pick_question(
        questions, stats, leitner_bin=deck.leitner_bin if deck else 0, last_question_id=last, rng=rng
    )
    question = (
        TheoryQuestionResponse(
            id=picked.id, type=picked.type, kind=picked.kind, prompt=picked.prompt,
            explain=picked.explain, payload=picked.payload,
        )
        if picked is not None
        else None
    )
    return TheoryCardResponse(
        id=card.id, name=card.name, topic=card_topic(card.name), category=card_category(card.name),
        cefr=card.cefr, step=card.step, image_url=image_url(card),
        content=parse_card_content(card.content), question=question,
        face_first="question" if _in_deck(deck) else "rule",
        leitner_bin=deck.leitner_bin if deck else 0,
        graduated=bool(deck and deck.graduated_at is not None),
    )


def review_cards(
    session: Session, *, user_id: int, request: CourseReviewRequest, now: datetime, rng: random.Random
) -> list[TheoryCardResponse]:
    native, learning = request.native_language, request.learning_language
    generation = course_generation(session, user_id=user_id, native=native, learning=learning)
    if generation is None:
        return []
    cards = [c for c in _pinned_cards(session, native, learning, generation) if c.content is not None]
    if request.card_ids:
        wanted = set(request.card_ids)
        cards = [c for c in cards if c.id in wanted]
    if request.topic:
        cards = [c for c in cards if card_topic(c.name) == request.topic]
    if request.cefr:
        cards = [c for c in cards if c.cefr == request.cefr]
    decks = _decks(session, user_id, [c.id for c in cards])
    if request.due_only:
        cards = [c for c in cards if _due(decks.get(c.id), now)]
    due = sorted((c for c in cards if _due(decks.get(c.id), now)), key=lambda c: (decks[c.id].next_review_at, c.step))
    rest = [c for c in cards if not _due(decks.get(c.id), now)]  # already in step order
    return [
        card_response(session, user_id=user_id, card=c, rng=rng, deck=decks.get(c.id))
        for c in (due + rest)[: request.max_n]
    ]


def card_for_user(
    session: Session, *, user_id: int, card_id: int, rng: random.Random
) -> Optional[TheoryCardResponse]:
    """One card, or None when unknown, without content, or outside the user's pinned generation."""
    card = session.get(TheoryCard, card_id)
    if card is None or card.content is None:
        return None
    generation = course_generation(
        session, user_id=user_id, native=card.native_language_code, learning=card.learning_language_code
    )
    if generation != card.generation:
        return None
    return card_response(session, user_id=user_id, card=card, rng=rng)


def lesson_theory_cards(
    session: Session, *, user_id: int, native: str, learning: str,
    mode: Literal["learned", "practice"], limit: int, now: datetime, rng: random.Random,
) -> list[TheoryCardResponse]:
    """Cards of the user's deck for a review lesson: the due ones, or the longest unreviewed."""
    generation = course_generation(session, user_id=user_id, native=native, learning=learning)
    if generation is None:
        return []
    cards = [c for c in _pinned_cards(session, native, learning, generation) if c.content is not None]
    decks = _decks(session, user_id, [c.id for c in cards])
    in_deck = [c for c in cards if _in_deck(decks.get(c.id))]
    if mode == "learned":
        picked = sorted(
            (c for c in in_deck if _due(decks[c.id], now)), key=lambda c: (decks[c.id].next_review_at, c.step)
        )
    else:
        picked = sorted(
            in_deck, key=lambda c: (decks[c.id].last_review_time is not None, decks[c.id].last_review_time or now, c.step)
        )
    return [
        card_response(session, user_id=user_id, card=c, rng=rng, deck=decks[c.id]) for c in picked[:limit]
    ]
