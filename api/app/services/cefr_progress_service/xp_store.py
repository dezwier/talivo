"""Load, increment, backfill, and reset per-skill XP."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Dict, List, Optional, Tuple

from sqlalchemy import and_
from sqlmodel import Session, select

from app.models.lemma import Lemma
from app.models.models import (
    Concept,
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
    """Add ``amount`` XP to a skill. Negative amounts deduct, floored at 0."""
    code = (language_code or "").strip().lower()
    if amount == 0 or not code or skill not in SKILL_KINDS:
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
        xp=max(0, current + int(amount)),
    )
    session.flush()
    updated = _row_for(session, user_id=user_id, language_code=code, skill=skill)
    return int(updated.xp) if updated is not None else max(0, current + int(amount))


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


def _source(kind: str, count: int, xp_each: int) -> Optional[Tuple[str, int, int]]:
    n = max(0, int(count))
    if n <= 0:
        return None
    return (kind, n, n * max(0, int(xp_each)))


def review_hops_for_bin(bin_n: int, graduation_bin: Optional[int] = None) -> int:
    """Pre-graduation bin advances earned by a unique word currently at ``bin_n``.

    Learn is bin 1. Each step through bins 2 .. ``graduation_bin - 1`` counts
    once. Reaching or passing the graduation bin does not add more review XP.
    """
    grad = (
        int(graduation_bin)
        if graduation_bin is not None
        else get_leitner_graduation_bin()
    )
    last_review_bin = max(1, grad - 1)
    return max(0, min(max(0, int(bin_n)), last_review_bin) - 1)


def unique_word_srs_state(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    exclude_uls_id: Optional[int] = None,
) -> Dict[str, Tuple[int, bool]]:
    """Distinct word tokens → (highest Leitner bin, currently graduated).

    Phrase and sentence cards split the same way as profile unique-word stats.
    Duplicate cards that share a token collapse to one entry. A token is
    graduated only while some remaining card is in the graduation bin — not
    merely because it once had ``graduated_at``. Deleted concepts drop out
    with their progress rows; unsubscribed-deck cards still count.
    """
    graduation_bin = get_leitner_graduation_bin()
    out: Dict[str, Tuple[int, bool]] = {}
    query = (
        select(UserLemmaScript, LemmaScript.text)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .join(Concept, Concept.id == Lemma.concept_id)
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
    )
    if exclude_uls_id is not None:
        query = query.where(UserLemmaScript.id != exclude_uls_id)
    for uls, term in session.exec(query).all():
        bin_n = int(uls.leitner_bin or 0)
        if bin_n <= 0:
            continue
        graduated = bin_n >= graduation_bin
        for word in unique_words_from_term(term):
            prev_bin, prev_grad = out.get(word, (0, False))
            out[word] = (max(prev_bin, bin_n), prev_grad or graduated)
    return out


def collect_xp_sources(
    session: Session, *, user_id: int, language_code: str
) -> Dict[str, List[Tuple[str, int, int]]]:
    """Activity counts and XP for each skill, from current user data.

    Vocabulary XP is unique-word: each distinct token earns learn once,
    one review per bin from 2 through the bin before graduation, and graduate
    once, whether it came from a word, phrase, or sentence card.
    """
    rewards = _rewards()
    vocab = rewards["vocabulary"]
    ling = rewards["linguistics"]
    talks = rewards["talks"]

    state = unique_word_srs_state(
        session, user_id=user_id, language_code=language_code
    )
    graduation_bin = get_leitner_graduation_bin()
    learned = len(state)
    reviewed = sum(
        review_hops_for_bin(max_bin, graduation_bin) for max_bin, _grad in state.values()
    )
    graduated = sum(1 for _max_bin, is_grad in state.values() if is_grad)

    vocabulary: List[Tuple[str, int, int]] = []
    for item in (
        _source("learn_word_card", learned, vocab["learn_word_card"]),
        _source("word_bin_advance", reviewed, vocab["word_bin_advance"]),
        _source("graduate_word", graduated, vocab["graduate_word"]),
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


def sync_skill_xp(
    session: Session, *, user_id: int, language_code: str
) -> Tuple[Dict[str, int], Dict[str, List[Tuple[str, int, int]]]]:
    """Rewrite stored XP from current activity so totals match the breakdown."""
    code = (language_code or "").strip().lower()
    empty_sources: Dict[str, List[Tuple[str, int, int]]] = {
        skill: [] for skill in _SKILL_LIST
    }
    if not code:
        return ({skill: 0 for skill in _SKILL_LIST}, empty_sources)
    sources = collect_xp_sources(
        session, user_id=user_id, language_code=code
    )
    amounts = {
        skill: sum(xp for _kind, _count, xp in rows)
        for skill, rows in sources.items()
    }
    for skill in _SKILL_LIST:
        target = amounts.get(skill, 0)
        row = _row_for(
            session, user_id=user_id, language_code=code, skill=skill
        )
        if row is None or int(row.xp) != target:
            _upsert_xp(
                session,
                user_id=user_id,
                language_code=code,
                skill=skill,
                xp=target,
            )
    session.flush()
    return amounts, sources


def ensure_xp_initialized(
    session: Session, *, user_id: int, language_code: str
) -> Dict[str, int]:
    """Create skill rows from history when this language has none yet.

    Existing rows are left alone so live awards can increment them. Progress
    reads call :func:`sync_skill_xp` to rewrite stale totals.
    """
    code = (language_code or "").strip().lower()
    if not code:
        return {skill: 0 for skill in _SKILL_LIST}
    if _has_any_xp_row(session, user_id=user_id, language_code=code):
        for skill in _SKILL_LIST:
            if _row_for(
                session, user_id=user_id, language_code=code, skill=skill
            ) is None:
                _upsert_xp(
                    session,
                    user_id=user_id,
                    language_code=code,
                    skill=skill,
                    xp=0,
                )
        session.flush()
        return get_skill_xp_map(session, user_id=user_id, language_code=code)
    amounts, _sources = sync_skill_xp(
        session, user_id=user_id, language_code=code
    )
    return amounts


def zero_skill_xp_for_language(
    session: Session, *, user_id: int, language_code: str
) -> None:
    """Zero stored XP after wiping cards. Progress reads resync from remaining activity."""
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
