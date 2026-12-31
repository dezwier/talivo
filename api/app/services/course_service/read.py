"""What the Course API shows: the board, one card, a review set."""
import random
from datetime import datetime
from typing import Literal, Optional

from sqlmodel import Session, select

from app.models.models import TheoryCard, TheoryQuestion, User, UserTheoryCard
from app.schemas.course import (
    CourseBoardResponse,
    CourseReviewRequest,
    CourseStep,
    TheoryCardContent,
    TheoryCardResponse,
    TheoryQuestionResponse,
)
from app.services.course_service.content import stored_content
from app.services.course_service.naming import card_category, card_topic
from app.services.course_service.new_generation import MIN_CARDS_FOR_COURSE
from app.services.course_service.pin import course_generation, followed_generation, move_unstarted
from app.services.course_service.question_pick import answer_stats, pick_question
from app.services.course_service.readings import (
    content_texts,
    question_texts,
    shown_readings,
    shows_readings,
)
from app.services.pack_access import open_theory_levels
from app.services.platform_config.service import (
    get_leitner_graduation_bin,
    get_leitner_review_bin_8_plus_hours,
    get_leitner_review_intervals_hours,
)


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


def _locked(card: TheoryCard, deck: Optional[UserTheoryCard], open_levels: Optional[frozenset[str]]) -> bool:
    """A card not in the user's deck yet, of a level they need Premium for."""
    return open_levels is not None and not _in_deck(deck) and card.cefr.strip().upper() not in open_levels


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


def _with_content(cards: list[TheoryCard]) -> list[tuple[TheoryCard, TheoryCardContent]]:
    """The cards that have content of a valid shape, with it, in their order."""
    out = []
    for card in cards:
        content = stored_content(card.id, card.content)
        if content is not None:
            out.append((card, content))
    return out


def has_course(session: Session, *, user_id: int, native: str, learning: str) -> bool:
    """Whether the generation the user follows (the one ``board`` would show) has
    at least ``MIN_CARDS_FOR_COURSE`` cards with content. Only reads: no pin is created, nothing
    is committed."""
    generation = followed_generation(session, user_id=user_id, native=native, learning=learning)
    if generation is None:
        return False
    rows = session.exec(
        select(TheoryCard.id, TheoryCard.content).where(
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
            TheoryCard.generation == generation,
            TheoryCard.card_llm_model.is_not(None),  # type: ignore[union-attr]  # a made card
        )
    )
    written = 0
    for card_id, content in rows:
        written += stored_content(card_id, content) is not None
        if written >= MIN_CARDS_FOR_COURSE:
            return True
    return False


def board(session: Session, *, user_id: int, native: str, learning: str, now: datetime) -> CourseBoardResponse:
    move_unstarted(session, user_id=user_id, native=native, learning=learning)
    generation = course_generation(session, user_id=user_id, native=native, learning=learning)
    steps: list[CourseStep] = []
    if generation is not None:
        cards = _pinned_cards(session, native, learning, generation)
        decks = _decks(session, user_id, [c.id for c in cards])
        open_levels = open_theory_levels(session, session.get(User, user_id))
        for card in cards:
            deck = decks.get(card.id)
            content = stored_content(card.id, card.content)
            title = content.title if content is not None else card.name.split(".")[-1]
            steps.append(
                CourseStep(
                    id=card.id, name=card.name, topic=card_topic(card.name),
                    category=card_category(card.name), cefr=card.cefr, step=card.step, title=title,
                    has_card=content is not None,
                    in_deck=_in_deck(deck), leitner_bin=deck.leitner_bin if deck else 0,
                    graduated=bool(deck and deck.graduated_at is not None), due=_due(deck, now),
                    practiced=bool(deck and deck.practiced_at is not None),
                    repetition=card.repetition,
                    locked=_locked(card, deck, open_levels),
                )
            )
    return CourseBoardResponse(
        native_language=native, learning_language=learning, generation=generation, steps=steps,
        graduation_bin=get_leitner_graduation_bin(),
        review_intervals_hours=get_leitner_review_intervals_hours(),
        review_interval_bin_8_plus_hours=get_leitner_review_bin_8_plus_hours(),
    )


def card_response(
    session: Session, *, user_id: int, card: TheoryCard, content: TheoryCardContent,
    rng: random.Random, deck: Optional[UserTheoryCard] = None,
) -> TheoryCardResponse:
    """The card with ``content`` (its stored content, read by ``stored_content``) and a question."""
    if deck is None:
        deck = _decks(session, user_id, [card.id]).get(card.id)
    questions = session.exec(
        select(TheoryQuestion).where(TheoryQuestion.theory_card_id == card.id).order_by(TheoryQuestion.sort_order, TheoryQuestion.id)
    ).all()
    stats, last = answer_stats(session, deck.id) if deck is not None else ({}, None)
    picked = pick_question(
        questions, stats, leitner_bin=deck.leitner_bin if deck else 0, last_question_id=last, rng=rng
    )
    # Readings: stored for the card and its questions together, sent with what shows them.
    language = card.learning_language_code
    reads = shows_readings(card.native_language_code, language)
    stored = content.readings
    question = (
        TheoryQuestionResponse(
            id=picked.id, type=picked.type, kind=picked.kind, prompt=picked.prompt,
            explain=picked.explain, payload=picked.payload,
            readings=shown_readings(
                stored, language, question_texts(picked.prompt, picked.explain, picked.payload or {})
            ) if reads else {},
        )
        if picked is not None
        else None
    )
    shown = shown_readings(stored, language, content_texts(content)) if reads else {}
    return TheoryCardResponse(
        id=card.id, name=card.name, topic=card_topic(card.name), category=card_category(card.name),
        cefr=card.cefr, step=card.step,
        content=content.model_copy(update={"readings": shown}), question=question,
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
    cards = _pinned_cards(session, native, learning, generation)
    if request.card_ids:
        wanted = set(request.card_ids)
        cards = [c for c in cards if c.id in wanted]
    if request.topic:
        cards = [c for c in cards if card_topic(c.name) == request.topic]
    if request.cefr:
        cards = [c for c in cards if c.cefr == request.cefr]
    shown = _with_content(cards)
    decks = _decks(session, user_id, [c.id for c, _ in shown])
    open_levels = open_theory_levels(session, session.get(User, user_id))
    shown = [(c, x) for c, x in shown if not _locked(c, decks.get(c.id), open_levels)]
    if request.due_only:
        shown = [(c, x) for c, x in shown if _due(decks.get(c.id), now)]
    due = sorted(
        ((c, x) for c, x in shown if _due(decks.get(c.id), now)),
        key=lambda pair: (decks[pair[0].id].next_review_at, pair[0].step),
    )
    rest = [(c, x) for c, x in shown if not _due(decks.get(c.id), now)]  # already in step order
    picked = (due + rest)[: request.max_n]
    if request.due_only:
        # A review takes the cards longest due, and asks them in no order: cards learned together
        # fall due together, so their due order is the course's.
        rng.shuffle(picked)
    return [
        card_response(session, user_id=user_id, card=c, content=x, rng=rng, deck=decks.get(c.id))
        for c, x in picked
    ]


def visible_card(
    session: Session, *, user_id: int, card_id: int
) -> Optional[tuple[TheoryCard, TheoryCardContent]]:
    """The card with its content, or None when unknown, without content, or outside the user's
    pinned generation."""
    card = session.get(TheoryCard, card_id)
    content = stored_content(card.id, card.content) if card is not None else None
    if card is None or content is None:
        return None
    generation = course_generation(
        session, user_id=user_id, native=card.native_language_code, learning=card.learning_language_code
    )
    if generation != card.generation:
        return None
    return card, content


def is_locked_card(session: Session, *, user: User, card: TheoryCard) -> bool:
    """The user needs Premium to open the card."""
    deck = _decks(session, user.id, [card.id]).get(card.id)
    return _locked(card, deck, open_theory_levels(session, user))


def lesson_theory_cards(
    session: Session, *, user_id: int, native: str, learning: str,
    mode: Literal["learned", "practice"], limit: int, now: datetime, rng: random.Random,
) -> list[TheoryCardResponse]:
    """Cards of the user's deck for a review lesson: the due ones, or the longest unreviewed."""
    generation = course_generation(session, user_id=user_id, native=native, learning=learning)
    if generation is None:
        return []
    cards = _pinned_cards(session, native, learning, generation)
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
    asked = _with_content(picked)[:limit]
    rng.shuffle(asked)  # which cards is by how long they wait; their order in the lesson is not
    return [
        card_response(session, user_id=user_id, card=c, content=x, rng=rng, deck=decks[c.id])
        for c, x in asked
    ]
