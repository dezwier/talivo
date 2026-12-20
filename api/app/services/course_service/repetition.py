"""Judging the repetition ("once" or "drill") of catalog cards made before the catalog prompt
judged it: one model call per pair, generation and level, on the cards without one."""
from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass

from sqlmodel import Session, col, select

from app.models.theory_card import TheoryCard
from app.services.course_service.catalog_prompt import REPETITION_RULE, repetition_of

_PROMPT = """You are reviewing the {level} cards of a {learning_name} course for speakers of {native_name}, in a
language-learning app. Each card teaches one atomic bit; learners review cards for weeks in Leitner
bins. Judge for every card how much reviewing its bit needs:
{repetition_rule}

Judge each card against the level as a whole. Keep "drill" for the patterns a learner uses in
nearly every sentence at this level and beyond; a form that follows a pattern another card drills,
a single word, a question word, a connector or a form to recognise rather than produce is "once".

The {level} cards, one per line (name | what it teaches | example):
{cards}

Return ONLY JSON (no markdown, no fences, no commentary), every card above exactly once:
{"cards":[{"name":"...","repetition":"once"}]}"""


@dataclass(frozen=True)
class Group:
    """A pair's cards of one generation and level without a repetition, in path order."""

    native: str
    learning: str
    generation: int
    cefr: str
    cards: list[TheoryCard]


def build_repetition_prompt(*, native_name: str, learning_name: str, level: str, cards: list[TheoryCard]) -> str:
    lines = "\n".join(f"{c.name} | {c.scope} | {c.example}" for c in cards)
    values = {
        "{repetition_rule}": REPETITION_RULE,
        "{cards}": lines,
        "{level}": level,
        "{learning_name}": learning_name,
        "{native_name}": native_name,
    }
    text = _PROMPT
    for token, value in values.items():
        text = text.replace(token, value)
    return text


def judgements_from_llm_payload(data: object) -> dict[str, str]:
    """name -> "once" | "drill" from ``{cards: [{name, repetition}]}`` or a name -> value mapping;
    anything else in it is left out."""
    if isinstance(data, dict) and isinstance(data.get("cards"), list):
        items = [(i.get("name"), i.get("repetition")) for i in data["cards"] if isinstance(i, dict)]
    elif isinstance(data, dict):
        items = list(data.items())
    else:
        raise ValueError("LLM output must be {cards: [...]} or a name mapping")
    out: dict[str, str] = {}
    for name, value in items:
        judged = repetition_of(value)
        if isinstance(name, str) and judged:
            out[name.strip()] = judged
    return out


def unjudged_groups(session: Session, *, natives=(), learnings=()) -> list[Group]:
    """Every pair's cards without a repetition, grouped by pair, generation and level (A1 first)."""
    query = select(TheoryCard).where(TheoryCard.repetition == None)  # noqa: E711
    if natives:
        query = query.where(col(TheoryCard.native_language_code).in_(list(natives)))
    if learnings:
        query = query.where(col(TheoryCard.learning_language_code).in_(list(learnings)))
    groups: dict[tuple[str, str, int, str], list[TheoryCard]] = defaultdict(list)
    for card in session.exec(query.order_by(TheoryCard.step, TheoryCard.id)).all():
        groups[(card.native_language_code, card.learning_language_code, card.generation, card.cefr)].append(card)
    return [Group(*key, cards=cards) for key, cards in sorted(groups.items())]


def apply_judgements(session: Session, cards: list[TheoryCard], judged: dict[str, str]) -> int:
    """Set each card's repetition the answer gave (the caller commits); returns how many."""
    count = 0
    for card in cards:
        value = judged.get(card.name)
        if value and card.repetition is None:
            card.repetition = value
            session.add(card)
            count += 1
    return count
