"""Leitner distribution response assembly for user lemma stats."""

from datetime import datetime

from sqlalchemy import and_, false, or_
from sqlalchemy.orm import aliased
from sqlalchemy.sql.expression import case
from sqlmodel import Session, func, select

from app.models.models import Concept, Lemma, LemmaScript, UserLemmaScript
from app.schemas.filter import StatsLeitnerRequest
from app.schemas.user_lemma_script import LeitnerBinData, LeitnerDistributionResponse
from app.services.filter_service.queries import build_filtered_query
from app.services.filter_service.visibility import apply_user_id_filter
from app.services.learning_status_service import parse_selected_learning_statuses
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.platform_config import (
    get_leitner_graduation_bin,
    get_leitner_review_bin_8_plus_hours,
    get_leitner_review_intervals_hours,
)
from app.services.user_lemma_stats_service.summary_queries import selected_script_ids_subquery


def _concept_filters_active(filter_config) -> bool:
    """True when topic/search/media filters require build_filtered_query."""
    if (filter_config.search or "").strip():
        return True
    if filter_config.has_images is not None:
        return True
    if filter_config.has_audio is not None:
        return True
    if filter_config.is_complete is not None:
        return True
    if filter_config.topic_ids is not None:
        return True
    if getattr(filter_config, "card_kinds", None):
        return True
    if filter_config.only_own_concepts:
        return True
    return False


def build_leitner_distribution_response(
    session: Session,
    *,
    user_id: int,
    request: StatsLeitnerRequest,
) -> LeitnerDistributionResponse:
    """Assemble a :class:`LeitnerDistributionResponse` for one user/language.

    Mirrors the historical inline implementation in
    ``endpoints.user_lemma_stats.get_leitner_distribution`` exactly: same
    aliases, same join shape, same handling of ``selected_learning_statuses``
    (including the ``false()`` short-circuit when the status list is empty).
    """
    from app.models.models import LanguageScript

    request.filter_config.user_id = user_id

    language_code = request.language_code.lower()
    request.filter_config.visible_languages = language_code
    request.filter_config.learning_language = language_code

    if _concept_filters_active(request.filter_config):
        concept_query = build_filtered_query(request.filter_config)
    else:
        # Skip topic/search/media joins; still restrict to concepts this user can see.
        concept_query = apply_user_id_filter(select(Concept), user_id, learning_language=language_code)
    filtered_concept_ids = select(concept_query.subquery().c.id)

    selected_script_ids = selected_script_ids_subquery(
        language_code=language_code,
        learning_script_codes=request.filter_config.learning_script_codes,
    )
    selected_learning_statuses = parse_selected_learning_statuses(
        request.filter_config.learning_status
    )
    graduation_bin = get_leitner_graduation_bin()
    default_text_subquery = build_default_script_text_subquery([language_code])

    lemma_alias2 = aliased(Lemma)
    user_lemma_alias2 = aliased(UserLemmaScript)
    current_time = datetime.utcnow()

    distribution_query = (
        select(
            func.coalesce(user_lemma_alias2.leitner_bin, 0).label("leitner_bin"),
            func.count(lemma_alias2.id).label("count"),
            func.sum(
                case(
                    (
                        and_(
                            user_lemma_alias2.next_review_at.isnot(None),
                            user_lemma_alias2.next_review_at <= current_time,
                        ),
                        1,
                    ),
                    else_=0,
                )
            ).label("count_due"),
            func.sum(
                case(
                    (
                        or_(
                            user_lemma_alias2.next_review_at.is_(None),
                            user_lemma_alias2.next_review_at > current_time,
                        ),
                        1,
                    ),
                    else_=0,
                )
            ).label("count_not_due"),
        )
        .select_from(lemma_alias2)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias2.id)
        .outerjoin(
            user_lemma_alias2,
            and_(
                user_lemma_alias2.lemma_id == lemma_alias2.id,
                user_lemma_alias2.user_id == user_id,
            ),
        )
        .where(
            lemma_alias2.language_code == language_code,
        )
        .group_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
        .order_by(func.coalesce(user_lemma_alias2.leitner_bin, 0))
    )
    distribution_query = distribution_query.where(
        lemma_alias2.concept_id.in_(filtered_concept_ids)  # type: ignore[attr-defined]
    )
    if selected_script_ids is not None:
        distribution_query = distribution_query.where(
            user_lemma_alias2.script_id.in_(selected_script_ids)
        )
    if selected_learning_statuses is not None:
        status_conditions = []
        if "new" in selected_learning_statuses:
            status_conditions.append(
                or_(
                    user_lemma_alias2.id.is_(None),
                    and_(
                        user_lemma_alias2.leitner_bin == 0,
                        user_lemma_alias2.last_review_time.is_(None),
                        user_lemma_alias2.next_review_at.is_(None),
                    ),
                )
            )
        if "due" in selected_learning_statuses:
            status_conditions.append(
                and_(
                    user_lemma_alias2.next_review_at.isnot(None),
                    user_lemma_alias2.next_review_at <= current_time,
                )
            )
        if "practiced" in selected_learning_statuses:
            status_conditions.append(
                and_(
                    user_lemma_alias2.leitner_bin >= 1,
                    user_lemma_alias2.leitner_bin < graduation_bin,
                )
            )
        if "graduated" in selected_learning_statuses:
            status_conditions.append(user_lemma_alias2.leitner_bin >= graduation_bin)
        if status_conditions:
            distribution_query = distribution_query.where(or_(*status_conditions))
        else:
            distribution_query = distribution_query.where(false())

    distribution_rows = session.exec(distribution_query).all()
    distribution = [
        LeitnerBinData(
            bin=row.leitner_bin,
            count=row.count,
            count_due=int(row.count_due or 0),
            count_not_due=int(row.count_not_due or 0),
        )
        for row in distribution_rows
    ]

    if (
        selected_learning_statuses is not None
        and "new" not in selected_learning_statuses
    ):
        new_concepts_count = 0
    else:
        new_row_condition = or_(
            UserLemmaScript.id.is_(None),  # type: ignore[attr-defined]
            and_(
                UserLemmaScript.leitner_bin == 0,
                UserLemmaScript.last_review_time.is_(None),  # type: ignore[attr-defined]
                UserLemmaScript.next_review_at.is_(None),  # type: ignore[attr-defined]
            ),
        )
        new_concepts_count_query = (
            select(func.count())
            .select_from(LemmaScript)
            .join(Lemma, Lemma.id == LemmaScript.lemma_id)
            .join(
                LanguageScript,
                and_(
                    LanguageScript.language_code == Lemma.language_code,
                    LanguageScript.script_id == LemmaScript.script_id,
                ),
            )
            .outerjoin(
                UserLemmaScript,
                and_(
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.lemma_id == LemmaScript.lemma_id,
                    UserLemmaScript.script_id == LemmaScript.script_id,
                ),
            )
            .where(
                Lemma.language_code == language_code,
                LemmaScript.text.isnot(None),
                LemmaScript.text != "",
                new_row_condition,
            )
        )
        new_concepts_count_query = new_concepts_count_query.where(
            Lemma.concept_id.in_(filtered_concept_ids)  # type: ignore[attr-defined]
        )
        if selected_script_ids is not None:
            new_concepts_count_query = new_concepts_count_query.where(
                LemmaScript.script_id.in_(selected_script_ids)
            )
        new_concepts_count = session.exec(new_concepts_count_query).one() or 0

    first_next_review_query = (
        select(func.min(user_lemma_alias2.next_review_at))
        .select_from(lemma_alias2)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias2.id)
        .join(
            user_lemma_alias2,
            and_(
                user_lemma_alias2.lemma_id == lemma_alias2.id,
                user_lemma_alias2.user_id == user_id,
            ),
        )
        .where(
            lemma_alias2.language_code == language_code,
            user_lemma_alias2.next_review_at.isnot(None),
        )
    )
    first_next_review_query = first_next_review_query.where(
        lemma_alias2.concept_id.in_(filtered_concept_ids)  # type: ignore[attr-defined]
    )
    if selected_script_ids is not None:
        first_next_review_query = first_next_review_query.where(
            user_lemma_alias2.script_id.in_(selected_script_ids)
        )
    if selected_learning_statuses is not None:
        first_next_status_conditions = []
        if "due" in selected_learning_statuses:
            first_next_status_conditions.append(
                and_(
                    user_lemma_alias2.next_review_at.isnot(None),
                    user_lemma_alias2.next_review_at <= current_time,
                )
            )
        if "practiced" in selected_learning_statuses:
            first_next_status_conditions.append(
                and_(
                    user_lemma_alias2.leitner_bin >= 1,
                    user_lemma_alias2.leitner_bin < graduation_bin,
                )
            )
        if "graduated" in selected_learning_statuses:
            first_next_status_conditions.append(
                user_lemma_alias2.leitner_bin >= graduation_bin
            )
        if first_next_status_conditions:
            first_next_review_query = first_next_review_query.where(
                or_(*first_next_status_conditions)
            )
        else:
            first_next_review_query = first_next_review_query.where(false())
    first_next_review_at = session.exec(first_next_review_query).one()

    return LeitnerDistributionResponse(
        language_code=language_code,
        distribution=distribution,
        new_concepts_count=new_concepts_count,
        first_next_review_at=first_next_review_at,
        graduation_bin=graduation_bin,
        review_intervals_hours=get_leitner_review_intervals_hours(),
        review_interval_bin_8_plus_hours=get_leitner_review_bin_8_plus_hours(),
    )
