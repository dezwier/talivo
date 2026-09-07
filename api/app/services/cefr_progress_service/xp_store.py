"""Load, increment, backfill, and reset per-skill XP."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Dict, List, Optional, Tuple

from sqlalchemy import and_
from sqlmodel import Session, select

from app.models.lemma import Lemma
from app.models.models import (
    GrammarCatalog,
    GrammarQuestion,
    LemmaScript,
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
from app.utils.text_utils import unique_words_from_term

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


def _source(
    kind: str, count: int, xp_each: int, *, xp: Optional[int] = None
) -> Optional[Tuple[str, int, int]]:
    n = max(0, int(count))
    if n <= 0:
        return None
    amount = max(0, int(xp)) if xp is not None else n * max(0, int(xp_each))
    return (kind, n, amount)


def collect_xp_sources(
    session: Session, *, user_id: int, language_code: str
) -> Dict[str, List[Tuple[str, int, int]]]:
    """Activity counts and XP for each skill, from current user data.

    Word-card source *counts* are distinct word tokens (same split as profile
    unique-word stats). XP still follows card events so it matches live awards.
    """
    rewards = _rewards()
    vocab = rewards["vocabulary"]
    ling = rewards["linguistics"]
    talks = rewards["talks"]
    graduation_bin = get_leitner_graduation_bin()

    word_learn: set[str] = set()
    word_reviewed: set[str] = set()
    word_grad: set[str] = set()
    word_learn_cards = word_advances = word_grad_cards = 0
    sentence_learn = sentence_advances = sentence_grad = 0
    rows = session.exec(
        select(UserLemmaScript, Lemma, LemmaScript.text)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .outerjoin(
            LemmaScript,
            and_(
                LemmaScript.lemma_id == UserLemmaScript.lemma_id,
                LemmaScript.script_id == UserLemmaScript.script_id,
            ),
        )
        .where(
            UserLemmaScript.user_id == user_id,
            Lemma.language_code == language_code,
        )
    ).all()
    for uls, lemma, term in rows:
        bin_n = int(uls.leitner_bin or 0)
        if bin_n <= 0:
            continue
        is_word = lemma_is_word_card(session, lemma)
        graduated = bin_n >= graduation_bin or uls.graduated_at is not None
        if is_word:
            words = unique_words_from_term(term)
            word_learn.update(words)
            word_learn_cards += 1
            word_advances += max(0, bin_n - 1)
            if bin_n >= 2:
                word_reviewed.update(words)
            if graduated:
                word_grad.update(words)
                word_grad_cards += 1
        else:
            sentence_learn += 1
            sentence_advances += max(0, bin_n - 1)
            if graduated:
                sentence_grad += 1

    vocabulary: List[Tuple[str, int, int]] = []
    for item in (
        _source(
            "learn_word_card",
            len(word_learn),
            vocab["learn_word_card"],
            xp=word_learn_cards * vocab["learn_word_card"],
        ),
        _source(
            "word_bin_advance",
            len(word_reviewed),
            vocab["word_bin_advance"],
            xp=word_advances * vocab["word_bin_advance"],
        ),
        _source(
            "graduate_word",
            len(word_grad),
            vocab["graduate_word"],
            xp=word_grad_cards * vocab["graduate_word"],
        ),
        _source(
            "learn_sentence_card", sentence_learn, vocab["learn_sentence_card"]
        ),
        _source(
            "sentence_bin_advance",
            sentence_advances,
            vocab["sentence_bin_advance"],
        ),
        _source(
            "graduate_sentence", sentence_grad, vocab["graduate_sentence"]
        ),
    ):
        if item is not None:
            vocabulary.append(item)

    read_ids = [
        int(cid)
        for cid in session.exec(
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
    theory: List[Tuple[str, int, int]] = []
    lesson = _source("complete_lesson", len(read_ids), ling["complete_lesson"])
    if lesson is not None:
        theory.append(lesson)
    quiz_count = 0
    if read_ids:
        quiz_count = len(
            session.exec(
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
        )
    exercise = _source(
        "standalone_exercise_success",
        quiz_count,
        ling["standalone_exercise_success"],
    )
    if exercise is not None:
        theory.append(exercise)

    talks_words = count_communication_words(
        session, user_id=user_id, language_code=language_code
    )
    communication: List[Tuple[str, int, int]] = []
    talks_source = _source("word_sent", talks_words, talks["word_sent"])
    if talks_source is not None:
        communication.append(talks_source)

    return {
        SKILL_VOCABULARY: vocabulary,
        SKILL_THEORY: theory,
        SKILL_COMMUNICATION: communication,
    }


def _backfill_amounts(
    session: Session, *, user_id: int, language_code: str
) -> Dict[str, int]:
    sources = collect_xp_sources(
        session, user_id=user_id, language_code=language_code
    )
    return {
        skill: sum(xp for _kind, _count, xp in rows)
        for skill, rows in sources.items()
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
