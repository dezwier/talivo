"""Overall CEFR from per-band content milestones, latched so it never drops."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Dict, List, Optional, Tuple

from sqlmodel import Session, func, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.models.grammar_question import GrammarQuestion
from app.models.lemma import Lemma
from app.models.models import (
    AiConversation,
    AiMessage,
    Topic,
    UserGrammar,
    UserGrammarQuestion,
    UserLanguageProgress,
    UserLemmaScript,
)
from app.schemas.cefr_progress import CefrMilestoneProgress, OverallCefrProgress
from app.services.cefr_progress_service.queries import credited_communication_words
from app.services.cefr_progress_service.thresholds import CEFR_LEVELS, NEXT_CEFR
from app.services.cefr_progress_service.xp_store import native_language_code, total_xp
from app.services.grammar_catalog_service.catalog_version import (
    latest_catalog_model_for_pair,
)
from app.services.platform_config import get_cefr_milestones, get_leitner_graduation_bin

ROLE_USER = "user"
MILESTONE_CARDS = "cards"
MILESTONE_LESSONS = "lessons"
MILESTONE_EXERCISES = "exercises"
MILESTONE_TALKS = "talks"


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _scalar(row) -> int:
    if row is None:
        return 0
    if isinstance(row, (int, float)):
        return int(row)
    return int(row[0] or 0)


def _vocab_topic_name(band: str) -> str:
    return f"{band} Vocab"


def _catalog_model_for_user(
    session: Session, *, user_id: int, language_code: str
) -> Optional[str]:
    native = native_language_code(session, user_id)
    if not native:
        return None
    from app.models.user_grammar_catalog import UserGrammarCatalog

    pin = session.exec(
        select(UserGrammarCatalog).where(
            UserGrammarCatalog.user_id == user_id,
            UserGrammarCatalog.native_language_code == native,
            UserGrammarCatalog.learning_language_code == language_code,
        )
    ).first()
    if pin is not None and str(pin.model or "").strip():
        return str(pin.model).strip()
    return latest_catalog_model_for_pair(
        session,
        native_language_code=native,
        learning_language_code=language_code,
    )


def count_band_vocab_concepts(session: Session, *, band: str) -> int:
    name = _vocab_topic_name(band)
    row = session.exec(
        select(func.count(func.distinct(ConceptTopic.concept_id)))
        .select_from(ConceptTopic)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(
            func.lower(func.trim(Topic.name)) == name.lower(),
            Topic.word_type == TopicWordType.WORDS,
            Topic.visibility == TopicVisibility.PUBLIC,
        )
    ).first()
    return _scalar(row)


def count_band_graduated_vocab_concepts(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    band: str,
) -> int:
    name = _vocab_topic_name(band)
    graduation_bin = get_leitner_graduation_bin()
    band_concepts = (
        select(ConceptTopic.concept_id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(
            func.lower(func.trim(Topic.name)) == name.lower(),
            Topic.word_type == TopicWordType.WORDS,
            Topic.visibility == TopicVisibility.PUBLIC,
        )
        .distinct()
        .subquery()
    )
    row = session.exec(
        select(func.count(func.distinct(Lemma.concept_id)))
        .select_from(UserLemmaScript)
        .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
        .where(
            UserLemmaScript.user_id == user_id,
            Lemma.language_code == language_code,
            UserLemmaScript.leitner_bin >= graduation_bin,
            Lemma.concept_id.in_(select(band_concepts.c.concept_id)),
        )
    ).first()
    return _scalar(row)


def _band_catalog_ids(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    band: str,
) -> List[int]:
    native = native_language_code(session, user_id)
    if not native:
        return []
    model = _catalog_model_for_user(
        session, user_id=user_id, language_code=language_code
    )
    query = select(GrammarCatalog).where(
        GrammarCatalog.native_language_code == native,
        GrammarCatalog.learning_language_code == language_code,
        GrammarCatalog.cefr == band,
    )
    if model:
        query = query.where(GrammarCatalog.model == model)
    features = session.exec(query).all()
    return [int(row.id) for row in features if row.id and catalog_has_article(row)]


def count_band_lessons(
    session: Session, *, user_id: int, language_code: str, band: str
) -> Tuple[int, int]:
    ids = _band_catalog_ids(
        session, user_id=user_id, language_code=language_code, band=band
    )
    target = len(ids)
    if target == 0:
        return 0, 0
    current = session.exec(
        select(func.count(UserGrammar.id)).where(
            UserGrammar.user_id == user_id,
            UserGrammar.is_read == True,  # noqa: E712
            UserGrammar.grammar_catalog_id.in_(ids),
        )
    ).first()
    return _scalar(current), target


def count_band_exercise_successes(
    session: Session, *, user_id: int, language_code: str, band: str
) -> int:
    row = session.exec(
        select(func.count(UserGrammarQuestion.id))
        .select_from(UserGrammarQuestion)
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
            GrammarCatalog.cefr == band,
        )
    ).first()
    return _scalar(row)


def count_band_talks_words(
    session: Session, *, user_id: int, language_code: str, band: str
) -> int:
    rows = session.exec(
        select(AiMessage.word_count, AiMessage.correct_word_count)
        .select_from(AiMessage)
        .join(AiConversation, AiConversation.id == AiMessage.conversation_id)
        .where(
            AiConversation.user_id == user_id,
            AiConversation.language_code == language_code,
            AiConversation.cefr_level == band,
            AiMessage.role == ROLE_USER,
        )
    ).all()
    return sum(
        credited_communication_words(word_count, correct_word_count)
        for word_count, correct_word_count in rows
    )


def band_milestones(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    band: str,
    config: Dict,
) -> List[CefrMilestoneProgress]:
    spec = config.get(band) or {}
    items: List[CefrMilestoneProgress] = []

    if spec.get("complete_all_words", True):
        target = count_band_vocab_concepts(session, band=band)
        current = count_band_graduated_vocab_concepts(
            session, user_id=user_id, language_code=language_code, band=band
        )
        current = min(current, target) if target else current
        items.append(
            CefrMilestoneProgress(
                kind=MILESTONE_CARDS,
                current=current,
                target=target,
                complete=target == 0 or current >= target,
            )
        )
    else:
        items.append(
            CefrMilestoneProgress(
                kind=MILESTONE_CARDS, current=0, target=0, complete=True
            )
        )

    if spec.get("complete_all_lessons", True):
        current, target = count_band_lessons(
            session, user_id=user_id, language_code=language_code, band=band
        )
        items.append(
            CefrMilestoneProgress(
                kind=MILESTONE_LESSONS,
                current=current,
                target=target,
                complete=target == 0 or current >= target,
            )
        )
    else:
        items.append(
            CefrMilestoneProgress(
                kind=MILESTONE_LESSONS, current=0, target=0, complete=True
            )
        )

    exercise_target = int(spec.get("successful_exercises") or 0)
    exercise_current = count_band_exercise_successes(
        session, user_id=user_id, language_code=language_code, band=band
    )
    items.append(
        CefrMilestoneProgress(
            kind=MILESTONE_EXERCISES,
            current=min(exercise_current, exercise_target) if exercise_target else exercise_current,
            target=exercise_target,
            complete=exercise_target == 0 or exercise_current >= exercise_target,
        )
    )

    talks_target = int(spec.get("talks_words") or 0)
    talks_current = count_band_talks_words(
        session, user_id=user_id, language_code=language_code, band=band
    )
    items.append(
        CefrMilestoneProgress(
            kind=MILESTONE_TALKS,
            current=min(talks_current, talks_target) if talks_target else talks_current,
            target=talks_target,
            complete=talks_target == 0 or talks_current >= talks_target,
        )
    )
    return items


def _cefr_rank(level: Optional[str]) -> int:
    if not level:
        return -1
    try:
        return CEFR_LEVELS.index(level)
    except ValueError:
        return -1


def _higher_cefr(a: Optional[str], b: Optional[str]) -> Optional[str]:
    return a if _cefr_rank(a) >= _cefr_rank(b) else b


def compute_earned_cefr(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    xp_total: int,
) -> Optional[str]:
    """Live CEFR from XP + completed content bands. None is Pre-A1."""
    if xp_total <= 0:
        return None
    config = get_cefr_milestones()
    level = "A1"
    for band in CEFR_LEVELS:
        nxt = NEXT_CEFR.get(band)
        if nxt is None:
            break
        milestones = band_milestones(
            session,
            user_id=user_id,
            language_code=language_code,
            band=band,
            config=config,
        )
        if all(item.complete for item in milestones):
            level = nxt
        else:
            break
    return level


def latch_cefr_level(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    computed: Optional[str],
) -> Optional[str]:
    """Store the max of computed and previously awarded CEFR. Does not commit."""
    code = (language_code or "").strip().lower()
    row = session.exec(
        select(UserLanguageProgress).where(
            UserLanguageProgress.user_id == user_id,
            UserLanguageProgress.language_code == code,
        )
    ).first()
    stored = row.cefr_level if row is not None else None
    awarded = _higher_cefr(computed, stored)
    if row is None:
        session.add(
            UserLanguageProgress(
                user_id=user_id,
                language_code=code,
                cefr_level=awarded,
                updated_at=_utcnow(),
            )
        )
    elif awarded != stored:
        row.cefr_level = awarded
        row.updated_at = _utcnow()
        session.add(row)
    session.flush()
    return awarded


def build_overall_cefr(
    session: Session,
    *,
    user_id: int,
    language_code: str,
) -> OverallCefrProgress:
    code = (language_code or "").strip().lower()
    if not code:
        return OverallCefrProgress(level=None, next_level="A1", milestones=[])

    xp_total = total_xp(session, user_id=user_id, language_code=code)
    computed = compute_earned_cefr(
        session, user_id=user_id, language_code=code, xp_total=xp_total
    )
    level = latch_cefr_level(
        session, user_id=user_id, language_code=code, computed=computed
    )
    config = get_cefr_milestones()
    if level is None:
        return OverallCefrProgress(level=None, next_level="A1", milestones=[])
    next_level = NEXT_CEFR.get(level)
    if next_level is None:
        milestones = band_milestones(
            session,
            user_id=user_id,
            language_code=code,
            band="C2",
            config=config,
        )
        return OverallCefrProgress(
            level="C2", next_level=None, milestones=milestones
        )
    # Milestones for the content band that unlocks next_level (A1 content → A2).
    milestones = band_milestones(
        session,
        user_id=user_id,
        language_code=code,
        band=level,
        config=config,
    )
    return OverallCefrProgress(
        level=level, next_level=next_level, milestones=milestones
    )
