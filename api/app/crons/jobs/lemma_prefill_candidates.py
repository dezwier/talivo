"""Which (concept, language) pairs the lemma prefill fills first: ``_candidate_rows``.

A pair is missing when it has no lemma, an incomplete one, or an AI-made one without a version of
the current text model (``current_model("text")``): a new model counts as missing everywhere, so
there is no separate rerun. A lemma a person typed (no version at all) is never redone.

Split from ``lemma_prefill`` (the job imports these names, and tests patch them there)."""

from __future__ import annotations

import logging
from typing import Any

from sqlalchemy import and_, exists, func, or_, select, true
from sqlalchemy.exc import OperationalError
from sqlmodel import Session

from app.crons.lib import exec_rows_with_retry
from app.crons.topic_filter import topic_level_key
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.lemma import Lemma
from app.models.lemma_version import LemmaVersion
from app.models.topic import Topic
from app.models.user import User
from app.services.ai_model_service import current_model
from app.services.filter_service.queries import concept_dictionary_visible_for_user
from app.services.lemma_service.script import (
    build_default_script_text_subquery,
    build_pronunciation_script_text_subquery,
)

logger = logging.getLogger(__name__)
CANDIDATE_QUERY_ATTEMPTS = 3


def _exec_rows_with_retry(session: Session, stmt: Any, *, label: str) -> list[Any]:
    """Shared retry helper bound to this job's name and attempt budget."""
    return exec_rows_with_retry(
        session,
        stmt,
        label=label,
        job_name="lemma_prefill",
        max_attempts=CANDIDATE_QUERY_ATTEMPTS,
    )


def lacks_current_version(model: str):
    """SQL: the lemma is AI-made (has a version) but none of ``model``."""
    return and_(
        exists().where(LemmaVersion.lemma_id == Lemma.id),
        ~exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model),
    )


def lemma_needing_version(session: Session, concept_id: int, language_code: str) -> int | None:
    """The id of this pair's lemma when it only lacks the current model's version (that version is
    added next to it: ids, user progress and audio stay); None when there is no such lemma."""
    row = session.exec(
        select(Lemma.id).where(
            Lemma.concept_id == concept_id,
            func.lower(Lemma.language_code) == language_code.strip().lower(),
            lacks_current_version(current_model("text")),
        )
    ).first()
    return int(row[0]) if row is not None else None


def _lemma_is_complete_for_prefill(
    session: Session,
    concept_id: int,
    language_code: str,
) -> bool:
    """True when a lemma row exists, has all required fields and the current model's version
    (or is a person's own, without versions): nothing to generate."""
    lang = language_code.strip().lower()
    default_text_subquery = build_default_script_text_subquery([lang])
    pronunciation_text_subquery = build_pronunciation_script_text_subquery()
    row = session.exec(
        select(
            Lemma.id,
            default_text_subquery.c.default_text,
            pronunciation_text_subquery.c.pronunciation_text,
            Lemma.ipa,
            Lemma.description,
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(
            Lemma.concept_id == concept_id,
            func.lower(Lemma.language_code) == lang,
        )
    ).first()
    if row is None:
        return False
    _lemma_id, default_text, pronunciation_text, ipa, description = row
    if _lemma_id is None:
        return False
    for value in (default_text, pronunciation_text, ipa, description):
        if value is None or str(value).strip() == "":
            return False
    return lemma_needing_version(session, concept_id, lang) is None


def _candidate_rows(
    session: Session,
    *,
    language_filter: set[str] | None,
    topic_filter: set[int] | None,
) -> list[tuple[int, str, int, int, int]]:
    """
    Returns sorted rows:
      (concept_id, language_code, total_priority_users, direct_users, public_deck_users)
    where:
    - direct_users counts users with concept visibility and language in {learning, native}
    - public_deck_users counts users by learning language for concepts on public topics
      (lower priority tie-breaker only)
    """
    default_text_subquery = build_default_script_text_subquery()
    pronunciation_text_subquery = build_pronunciation_script_text_subquery()
    learning_lang = func.lower(func.trim(User.lang_learning))
    native_lang = func.lower(func.trim(User.lang_native))
    needs_version = lacks_current_version(current_model("text"))
    allowed_concepts = None
    if topic_filter is not None:
        allowed_concepts = (
            select(ConceptTopic.concept_id)
            .where(ConceptTopic.topic_id.in_(list(topic_filter)))
            .distinct()
        )

    def _missing_or_incomplete_for(lang_expr: Any) -> Any:
        return and_(
            or_(
                Lemma.id.is_(None),
                default_text_subquery.c.default_text.is_(None),
                func.trim(default_text_subquery.c.default_text) == "",
                pronunciation_text_subquery.c.pronunciation_text.is_(None),
                func.trim(pronunciation_text_subquery.c.pronunciation_text) == "",
                Lemma.ipa.is_(None),
                func.trim(Lemma.ipa) == "",
                Lemma.description.is_(None),
                func.trim(Lemma.description) == "",
                needs_version,
            ),
            lang_expr.isnot(None),
            func.trim(lang_expr) != "",
        )

    learning_user_rows = (
        select(
            Concept.id.label("concept_id"),
            learning_lang.label("language_code"),
            User.id.label("user_id"),
        )
        .select_from(User)
        .join(Concept, concept_dictionary_visible_for_user(User.id))
        .outerjoin(
            Lemma,
            and_(
                Lemma.concept_id == Concept.id,
                func.lower(Lemma.language_code) == learning_lang,
            ),
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(_missing_or_incomplete_for(learning_lang))
    )
    if allowed_concepts is not None:
        learning_user_rows = learning_user_rows.where(Concept.id.in_(allowed_concepts))
    if language_filter is not None:
        learning_user_rows = learning_user_rows.where(learning_lang.in_(list(language_filter)))

    native_user_rows = (
        select(
            Concept.id.label("concept_id"),
            native_lang.label("language_code"),
            User.id.label("user_id"),
        )
        .select_from(User)
        .join(Concept, concept_dictionary_visible_for_user(User.id))
        .outerjoin(
            Lemma,
            and_(
                Lemma.concept_id == Concept.id,
                func.lower(Lemma.language_code) == native_lang,
            ),
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(_missing_or_incomplete_for(native_lang))
    )
    if allowed_concepts is not None:
        native_user_rows = native_user_rows.where(Concept.id.in_(allowed_concepts))
    if language_filter is not None:
        native_user_rows = native_user_rows.where(native_lang.in_(list(language_filter)))

    direct_union = learning_user_rows.union_all(native_user_rows).subquery()
    direct_stmt = (
        select(
            direct_union.c.concept_id,
            direct_union.c.language_code,
            func.count(func.distinct(direct_union.c.user_id)).label("direct_users"),
        )
        .group_by(direct_union.c.concept_id, direct_union.c.language_code)
    )

    public_stmt = (
        select(
            Concept.id,
            learning_lang.label("language_code"),
            func.count(func.distinct(User.id)).label("public_users"),
        )
        .select_from(Concept)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .join(User, true())
        .outerjoin(
            Lemma,
            and_(
                Lemma.concept_id == Concept.id,
                func.lower(Lemma.language_code) == learning_lang,
            ),
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(Topic.visibility == TopicVisibility.PUBLIC.value)
        .where(_missing_or_incomplete_for(learning_lang))
        .group_by(Concept.id, learning_lang)
    )
    if allowed_concepts is not None:
        public_stmt = public_stmt.where(Concept.id.in_(allowed_concepts))
    if language_filter is not None:
        public_stmt = public_stmt.where(learning_lang.in_(list(language_filter)))

    direct_counts: dict[tuple[int, str], int] = {}
    for concept_id_raw, language_code_raw, count_raw in _exec_rows_with_retry(
        session,
        direct_stmt,
        label="direct candidate aggregation",
    ):
        if concept_id_raw is None:
            continue
        language_code = str(language_code_raw or "").strip().lower()
        if not language_code:
            continue
        direct_counts[(int(concept_id_raw), language_code)] = int(count_raw or 0)

    public_counts: dict[tuple[int, str], int] = {}
    try:
        public_rows = _exec_rows_with_retry(
            session,
            public_stmt,
            label="public candidate aggregation",
        )
    except OperationalError:
        # Keep the cron useful even if enrichment query is too heavy/fragile.
        logger.warning(
            "lemma_prefill continuing without public-topic enrichment after repeated DB failures"
        )
        public_rows = []
    for concept_id_raw, language_code_raw, count_raw in public_rows:
        if concept_id_raw is None:
            continue
        language_code = str(language_code_raw or "").strip().lower()
        if not language_code:
            continue
        public_counts[(int(concept_id_raw), language_code)] = int(count_raw or 0)

    out: list[tuple[int, str, int, int, int]] = []
    keys = set(direct_counts.keys()) | set(public_counts.keys())
    for concept_id, language_code in keys:
        direct_users = int(direct_counts.get((concept_id, language_code), 0))
        public_users = int(public_counts.get((concept_id, language_code), 0))
        total_priority_users = direct_users + public_users
        if total_priority_users <= 0:
            continue
        out.append((concept_id, language_code, total_priority_users, direct_users, public_users))

    topic_name_by_concept: dict[int, str] = {}
    if out:
        concept_ids = {concept_id for concept_id, _, _, _, _ in out}
        for concept_id_raw, topic_name_raw in _exec_rows_with_retry(
            session,
            (
                select(
                    Concept.id,
                    func.min(func.lower(func.trim(Topic.name))),
                )
                .select_from(Concept)
                .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
                .join(Topic, Topic.id == ConceptTopic.topic_id)
                .where(Concept.id.in_(concept_ids))
                .where(
                    Topic.id.in_(list(topic_filter))
                    if topic_filter is not None
                    else Topic.visibility == TopicVisibility.PUBLIC.value
                )
                .group_by(Concept.id)
            ),
            label="topic name lookup for candidate ordering",
        ):
            if concept_id_raw is None:
                continue
            topic_name_by_concept[int(concept_id_raw)] = (topic_name_raw or "").strip().lower()

    # Priority (stable sorts, least significant first):
    # 1) topic level (A1.1 before A1.2 before A2; a card's lowest topic; no topic last), so a
    #    level is done in every language before the next level starts
    # 2) direct users (learning/native with real concept visibility)
    # 3) public-topic users (learning language only)
    # 4) stable tie-breakers
    out.sort(key=lambda r: r[1])
    out.sort(key=lambda r: r[0])
    out.sort(key=lambda r: r[4], reverse=True)
    out.sort(key=lambda r: r[3], reverse=True)
    out.sort(key=lambda r: topic_level_key(topic_name_by_concept.get(r[0])))
    return out
