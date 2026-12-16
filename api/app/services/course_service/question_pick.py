"""Which question of a theory card's bank goes on the back of one review."""
import random
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from datetime import datetime
from typing import Optional

from sqlmodel import Session, select

from app.models.models import Exercise, TheoryQuestion

SUCCESS = "success"  # the result Leitner counts as success; a hint is not one
THEORY_MAX_BIN = 2  # bins up to this recall the rule; higher bins apply it


@dataclass(frozen=True)
class AnswerStat:
    question_id: int
    last_answered_at: datetime
    last_succeeded: bool


def answer_stats(
    session: Session, user_theory_card_id: int
) -> tuple[dict[int, AnswerStat], Optional[int]]:
    """Per question its latest answer, and the question answered last on this card."""
    rows = session.exec(
        select(Exercise)
        .where(
            Exercise.user_theory_card_id == user_theory_card_id,
            Exercise.theory_question_id.is_not(None),
        )
        .order_by(Exercise.end_time, Exercise.id)
    ).all()
    stats: dict[int, AnswerStat] = {}
    last_question_id: Optional[int] = None
    for row in rows:  # ascending, so a later row replaces an earlier one
        stats[row.theory_question_id] = AnswerStat(
            row.theory_question_id, row.end_time, row.result == SUCCESS
        )
        last_question_id = row.theory_question_id
    return stats, last_question_id


def pick_question(
    questions: Sequence[TheoryQuestion],
    stats: Mapping[int, AnswerStat],
    *,
    leitner_bin: int,
    last_question_id: Optional[int],
    rng: random.Random,
) -> Optional[TheoryQuestion]:
    """An unseen question, else a failed one (oldest first), else the oldest answered."""
    active = [q for q in questions if q.retired_at is None]
    others = [q for q in active if q.id != last_question_id]
    pool = others or active
    if not pool:
        return None
    kind = "theory" if leitner_bin <= THEORY_MAX_BIN else "practice"
    pool = [q for q in pool if q.kind == kind] or pool

    unseen = [q for q in pool if q.id not in stats]
    if unseen:
        return rng.choice(unseen)
    failed = [q for q in pool if not stats[q.id].last_succeeded]
    candidates = failed or pool
    return min(candidates, key=lambda q: (stats[q.id].last_answered_at, q.id))
