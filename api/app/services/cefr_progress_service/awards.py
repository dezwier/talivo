"""Award vocabulary / theory / communication XP from live events."""

from __future__ import annotations

from sqlmodel import Session

from app.models.lemma import Lemma
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_skill_xp import SKILL_COMMUNICATION, SKILL_THEORY, SKILL_VOCABULARY
from app.services.cefr_progress_service.card_kind import lemma_is_word_card
from app.services.cefr_progress_service.xp_store import add_skill_xp
from app.services.platform_config import get_xp_rewards


def award_vocabulary_srs_xp(
    session: Session,
    *,
    user_lemma_script: UserLemmaScript,
    language_code: str,
    first_learn: bool,
    bin_increased: bool,
    graduated: bool,
) -> int:
    """XP for one SRS update. ``first_learn`` does not also grant bin-advance XP."""
    code = (language_code or "").strip().lower()
    if not code or user_lemma_script.user_id is None:
        return 0
    lemma = session.get(Lemma, user_lemma_script.lemma_id)
    if lemma is None:
        return 0
    rewards = get_xp_rewards()["vocabulary"]
    is_word = lemma_is_word_card(session, lemma)
    amount = 0
    if first_learn:
        amount += int(
            rewards["learn_word_card"] if is_word else rewards["learn_sentence_card"]
        )
    elif bin_increased:
        amount += int(
            rewards["word_bin_advance"] if is_word else rewards["sentence_bin_advance"]
        )
    if graduated:
        amount += int(
            rewards["graduate_word"] if is_word else rewards["graduate_sentence"]
        )
    if amount <= 0:
        return 0
    return add_skill_xp(
        session,
        user_id=int(user_lemma_script.user_id),
        language_code=code,
        skill=SKILL_VOCABULARY,
        amount=amount,
    )


def award_theory_lesson_xp(
    session: Session, *, user_id: int, language_code: str
) -> int:
    code = (language_code or "").strip().lower()
    if not code:
        return 0
    amount = int(get_xp_rewards()["linguistics"]["complete_lesson"])
    return add_skill_xp(
        session,
        user_id=user_id,
        language_code=code,
        skill=SKILL_THEORY,
        amount=amount,
    )


def award_theory_exercise_xp(
    session: Session, *, user_id: int, language_code: str
) -> int:
    code = (language_code or "").strip().lower()
    if not code:
        return 0
    amount = int(get_xp_rewards()["linguistics"]["standalone_exercise_success"])
    return add_skill_xp(
        session,
        user_id=user_id,
        language_code=code,
        skill=SKILL_THEORY,
        amount=amount,
    )


def award_communication_words_xp(
    session: Session, *, user_id: int, language_code: str, word_count: int
) -> int:
    code = (language_code or "").strip().lower()
    words = max(0, int(word_count))
    if not code or words <= 0:
        return 0
    amount = words * int(get_xp_rewards()["talks"]["word_sent"])
    return add_skill_xp(
        session,
        user_id=user_id,
        language_code=code,
        skill=SKILL_COMMUNICATION,
        amount=amount,
    )
