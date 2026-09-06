"""Load, increment, backfill, and reset per-skill XP."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Dict, Optional

from sqlmodel import Session, select

from app.models.lemma import Lemma
from app.models.models import (
    GrammarCatalog,
    GrammarQuestion,
    User,
    UserGrammar,
    UserGrammarQuestion,
    UserLanguageProgress,
    UserLemmaScript,
    UserSkillXp,
)
from app.models.user_skill_xp import (
    SKILL_COMMUNICATION,
    SKILL_KINDS,
    SKILL_THEORY,
    SKILL_VOCABULARY,
)
from app.services.cefr_progress_service.card_kind import lemma_is_word_card
from app.services.cefr_progress_service.queries import count_communication_words
from app.services.platform_config import get_leitner_graduation_bin, get_xp_rewards

_SKILL_LIST = list(SKILL_KINDS)


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _rewards():
    return get_xp_rewards()


def get_skill_xp_map(
    session: Session, *, user_id: int, language_code: str
) -> Dict[str, int]:
    """XP per skill; missing skills are 0."""
    rows = session.exec(
        select(UserSkillXp).where(
            UserSkillXp.user_id == user_id,
            UserSkillXp.language_code == language_code,
        )
    ).all()
    out = {skill: 0 for skill in _SKILL_LIST}
    for row in rows:
        if row.skill in out:
            out[row.skill] = max(0, int(row.xp))
    return out


def _row_for(
    session: Session, *, user_id: int, language_code: str, skill: str
) -> Optional[UserSkillXp]:
    return session.exec(
        select(UserSkillXp).where(
            UserSkillXp.user_id == user_id,
            UserSkillXp.language_code == language_code,
            UserSkillXp.skill == skill,
        )
    ).first()


def _upsert_xp(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    skill: str,
    xp: int,
) -> UserSkillXp:
    now = _utcnow()
    row = _row_for(
        session, user_id=user_id, language_code=language_code, skill=skill
    )
    amount = max(0, int(xp))
    if row is None:
        row = UserSkillXp(
            user_id=user_id,
            language_code=language_code,
            skill=skill,
            xp=amount,
            updated_at=now,
        )
        session.add(row)
    else:
        row.xp = amount
        row.updated_at = now
        session.add(row)
    return row


def add_skill_xp(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    skill: str,
    amount: int,
) -> int:
    """Add ``amount`` XP to a skill. No-ops for non-positive amounts. Does not commit."""
    code = (language_code or "").strip().lower()
    if amount <= 0 or not code or skill not in SKILL_KINDS:
        existing = _row_for(
            session, user_id=user_id, language_code=code, skill=skill
        )
        return int(existing.xp) if existing is not None else 0
    row = _row_for(session, user_id=user_id, language_code=code, skill=skill)
    current = int(row.xp) if row is not None else 0
    _upsert_xp(
        session,
        user_id=user_id,
        language_code=code,
        skill=skill,
        xp=current + int(amount),
    )
    session.flush()
    updated = _row_for(session, user_id=user_id, language_code=code, skill=skill)
    return int(updated.xp) if updated is not None else current + int(amount)


def _has_any_xp_row(
    session: Session, *, user_id: int, language_code: str
) -> bool:
    return (
        session.exec(
            select(UserSkillXp.id).where(
                UserSkillXp.user_id == user_id,
                UserSkillXp.language_code == language_code,
            )
        ).first()
        is not None
    )


def _backfill_amounts(
    session: Session, *, user_id: int, language_code: str
) -> Dict[str, int]:
    rewards = _rewards()
    vocab = rewards["vocabulary"]
    ling = rewards["linguistics"]
    talks = rewards["talks"]
    graduation_bin = get_leitner_graduation_bin()

    vocabulary_xp = 0
    rows = session.exec(
        select(UserLemmaScript, Lemma)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .where(
            UserLemmaScript.user_id == user_id,
            Lemma.language_code == language_code,
        )
    ).all()
    for uls, lemma in rows:
        bin_n = int(uls.leitner_bin or 0)
        if bin_n <= 0:
            continue
        is_word = lemma_is_word_card(session, lemma)
        if is_word:
            vocabulary_xp += int(vocab["learn_word_card"])
            vocabulary_xp += int(vocab["word_bin_advance"]) * max(0, bin_n - 1)
            if bin_n >= graduation_bin or uls.graduated_at is not None:
                vocabulary_xp += int(vocab["graduate_word"])
        else:
            vocabulary_xp += int(vocab["learn_sentence_card"])
            vocabulary_xp += int(vocab["sentence_bin_advance"]) * max(0, bin_n - 1)
            if bin_n >= graduation_bin or uls.graduated_at is not None:
                vocabulary_xp += int(vocab["graduate_sentence"])

    read_ids = [
        int(catalog_id)
        for catalog_id in session.exec(
            select(UserGrammar.grammar_catalog_id)
            .join(
                GrammarCatalog,
                GrammarCatalog.id == UserGrammar.grammar_catalog_id,
            )
            .where(
                UserGrammar.user_id == user_id,
                UserGrammar.is_read == True,  # noqa: E712
                GrammarCatalog.learning_language_code == language_code,
            )
        ).all()
    ]
    theory_xp = int(ling["complete_lesson"]) * len(read_ids)
    if read_ids:
        quiz_count = session.exec(
            select(UserGrammarQuestion.id)
            .join(
                GrammarQuestion,
                GrammarQuestion.id == UserGrammarQuestion.grammar_question_id,
            )
            .join(
                GrammarCatalog,
                GrammarCatalog.id == GrammarQuestion.grammar_catalog_id,
            )
            .where(
                UserGrammarQuestion.user_id == user_id,
                UserGrammarQuestion.succeeded == True,  # noqa: E712
                GrammarCatalog.learning_language_code == language_code,
                GrammarCatalog.id.in_(read_ids),
            )
        ).all()
        theory_xp += int(ling["standalone_exercise_success"]) * len(quiz_count)

    communication_xp = count_communication_words(
        session, user_id=user_id, language_code=language_code
    ) * int(talks["word_sent"])

    return {
        SKILL_VOCABULARY: vocabulary_xp,
        SKILL_THEORY: theory_xp,
        SKILL_COMMUNICATION: communication_xp,
    }


def ensure_xp_initialized(
    session: Session, *, user_id: int, language_code: str
) -> Dict[str, int]:
    """Create skill rows for this language, backfilling once from history."""
    code = (language_code or "").strip().lower()
    if not code:
        return {skill: 0 for skill in _SKILL_LIST}
    if _has_any_xp_row(session, user_id=user_id, language_code=code):
        for skill in _SKILL_LIST:
            if _row_for(session, user_id=user_id, language_code=code, skill=skill) is None:
                _upsert_xp(
                    session,
                    user_id=user_id,
                    language_code=code,
                    skill=skill,
                    xp=0,
                )
        session.flush()
        return get_skill_xp_map(session, user_id=user_id, language_code=code)

    amounts = _backfill_amounts(session, user_id=user_id, language_code=code)
    for skill in _SKILL_LIST:
        _upsert_xp(
            session,
            user_id=user_id,
            language_code=code,
            skill=skill,
            xp=amounts.get(skill, 0),
        )
    session.flush()
    return amounts


def zero_skill_xp_for_language(
    session: Session, *, user_id: int, language_code: str
) -> None:
    """Keep rows so later reads do not re-backfill historical activity."""
    code = (language_code or "").strip().lower()
    if not code:
        return
    for skill in _SKILL_LIST:
        _upsert_xp(
            session, user_id=user_id, language_code=code, skill=skill, xp=0
        )
    latch = session.exec(
        select(UserLanguageProgress).where(
            UserLanguageProgress.user_id == user_id,
            UserLanguageProgress.language_code == code,
        )
    ).first()
    if latch is None:
        session.add(
            UserLanguageProgress(
                user_id=user_id,
                language_code=code,
                cefr_level=None,
                updated_at=_utcnow(),
            )
        )
    else:
        latch.cefr_level = None
        latch.updated_at = _utcnow()
        session.add(latch)
    session.flush()


def delete_skill_xp_for_user(session: Session, *, user_id: int) -> None:
    for row in session.exec(
        select(UserSkillXp).where(UserSkillXp.user_id == user_id)
    ).all():
        session.delete(row)
    for row in session.exec(
        select(UserLanguageProgress).where(UserLanguageProgress.user_id == user_id)
    ).all():
        session.delete(row)


def total_xp(
    session: Session, *, user_id: int, language_code: str
) -> int:
    amounts = get_skill_xp_map(session, user_id=user_id, language_code=language_code)
    return sum(amounts.values())


def native_language_code(session: Session, user_id: int) -> str:
    user = session.get(User, user_id)
    if user is None:
        return ""
    return (user.lang_native or "").strip().lower()
