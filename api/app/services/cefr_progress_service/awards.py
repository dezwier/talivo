"""Award vocabulary / theory / communication XP from live events."""

from __future__ import annotations

from sqlmodel import Session

from app.models.lemma import Lemma
from app.models.models import LemmaScript
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_skill_xp import SKILL_COMMUNICATION, SKILL_THEORY, SKILL_VOCABULARY
from app.services.cefr_progress_service.xp_store import (
    add_skill_xp,
    review_hops_for_bin,
    unique_word_srs_state,
)
from app.services.platform_config import get_leitner_graduation_bin, get_xp_rewards
from app.utils.text_utils import unique_words_from_term


def award_vocabulary_srs_xp(
    session: Session,
    *,
    user_lemma_script: UserLemmaScript,
    language_code: str,
    first_learn: bool,
    bin_increased: bool,
    graduated: bool,
    previous_bin: int = 0,
) -> int:
    """XP for one SRS update, once per unique word token.

    Phrase and sentence cards split into words. Duplicate cards that share a
    token do not earn again. ``first_learn`` does not also grant bin-advance XP.
    Review XP is one hop per bin from 2 through the bin before graduation,
    granted or deducted as the unique word's highest remaining card moves.
    Graduate XP is granted when a token first reaches the graduation bin and
    deducted when it drops below. ``graduated`` and ``bin_increased`` are
    ignored; bins are the source of truth.
    """
    del graduated, bin_increased
    code = (language_code or "").strip().lower()
    if not code or user_lemma_script.user_id is None:
        return 0
    lemma = session.get(Lemma, user_lemma_script.lemma_id)
    if lemma is None:
        return 0
    script = session.get(
        LemmaScript,
        (user_lemma_script.lemma_id, user_lemma_script.script_id),
    )
    words = unique_words_from_term(None if script is None else script.text)
    if not words:
        return 0
    other = unique_word_srs_state(
        session,
        user_id=int(user_lemma_script.user_id),
        language_code=code,
        exclude_uls_id=user_lemma_script.id,
    )
    rewards = get_xp_rewards()["vocabulary"]
    this_bin = int(user_lemma_script.leitner_bin or 0)
    prev_bin = max(0, int(previous_bin))
    graduation_bin = get_leitner_graduation_bin()
    amount = 0
    if first_learn:
        learn = int(rewards["learn_word_card"])
        for word in words:
            if other.get(word, (0, False))[0] <= 0:
                amount += learn
    else:
        hop = int(rewards["word_bin_advance"])
        for word in words:
            other_bin = other.get(word, (0, False))[0]
            old_max = max(other_bin, prev_bin)
            new_max = max(other_bin, this_bin)
            hops_delta = review_hops_for_bin(
                new_max, graduation_bin
            ) - review_hops_for_bin(old_max, graduation_bin)
            if hops_delta:
                amount += hops_delta * hop
        grad = int(rewards["graduate_word"])
        this_graduated = this_bin >= graduation_bin
        prev_graduated = prev_bin >= graduation_bin
        if this_graduated != prev_graduated:
            for word in words:
                if other.get(word, (0, False))[1]:
                    continue
                amount += grad if this_graduated else -grad
    if amount == 0:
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
