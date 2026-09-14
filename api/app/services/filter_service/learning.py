"""Leitner-bin and learning-status filters for concept queries."""
from datetime import datetime
from typing import List, Optional

from sqlalchemy import and_
from sqlmodel import select, or_

from app.models.models import Concept, Lemma
from app.models.user_lemma_script import UserLemmaScript
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.platform_config import get_leitner_graduation_bin


def _new_concepts_subquery(user_id: int, visible_language_codes: Optional[List[str]]):
    """Concepts that have NO user_lemma_script for this user in learning/visible language.
    New cards = concepts that don't have any row in user_lemma_script for the logged-in user
    for lemmas in the visible language.
    Returns a subquery usable in Concept.id.in_(...).
    """
    default_text_subquery = build_default_script_text_subquery(visible_language_codes)

    # Concepts that have at least one lemma in visible language (with valid default script text)
    with_visible_lemma = select(default_text_subquery.c.concept_id).distinct()
    if visible_language_codes:
        with_visible_lemma = with_visible_lemma.where(
            default_text_subquery.c.language_code.in_(visible_language_codes)
        )
    # Concepts that have any user_lemma_script for this user (in visible language)
    has_user_lemma = (
        select(Lemma.concept_id)
        .join(
            UserLemmaScript,
            and_(
                UserLemmaScript.lemma_id == Lemma.id,
                UserLemmaScript.user_id == user_id,
            ),
        )
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .distinct()
    )
    if visible_language_codes:
        has_user_lemma = has_user_lemma.where(Lemma.language_code.in_(visible_language_codes))
    # New = concept has visible lemma AND concept has no user_lemma_script row for this user
    return select(Concept.id).where(
        Concept.id.in_(with_visible_lemma),
        ~Concept.id.in_(has_user_lemma)
    )


def apply_leitner_bins_filter(query, leitner_bin_list: Optional[List[int]], user_id: Optional[int], visible_language_codes: Optional[List[str]]):
    """Apply leitner_bins filter to concept query.

    Optimization: If leitner_bin_list is None or empty, return query unchanged (skip join).
    Otherwise, filters concepts where at least one lemma has a user_lemma_script with the specified bin.

    Bin 0 = "new" = concepts that have NO user_lemma_script for this user in learning/visible language.
    Other bins = concepts that have user_lemma_script rows with that leitner_bin.
    """
    if not leitner_bin_list or len(leitner_bin_list) == 0:
        # All bins selected - skip join
        return query

    if user_id is None:
        # Cannot filter by bins without user_id
        return query

    bins_without_zero = [b for b in leitner_bin_list if b != 0]
    include_new = 0 in leitner_bin_list

    if include_new and not bins_without_zero:
        # Only "new" (bin 0) selected: concepts with no user_lemma_script for user in visible language
        return query.where(Concept.id.in_(_new_concepts_subquery(user_id, visible_language_codes)))
    if include_new and bins_without_zero:
        # New + other bins: new concepts OR concepts with user_lemma_script in those bins
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        user_lemma_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin.in_(bins_without_zero)
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            user_lemma_subquery = user_lemma_subquery.where(Lemma.language_code.in_(visible_language_codes))
        return query.where(
            or_(
                Concept.id.in_(_new_concepts_subquery(user_id, visible_language_codes)),
                Concept.id.in_(user_lemma_subquery)
            )
        )
    # Only explicit bins (no bin 0)
    default_text_subquery = build_default_script_text_subquery(visible_language_codes)
    user_lemma_subquery = (
        select(Lemma.concept_id)
        .join(
            UserLemmaScript,
            and_(
                UserLemmaScript.lemma_id == Lemma.id,
                UserLemmaScript.user_id == user_id,
                UserLemmaScript.leitner_bin.in_(bins_without_zero)
            )
        )
        .join(
            default_text_subquery,
            default_text_subquery.c.lemma_id == Lemma.id,
        )
        .distinct()
    )
    if visible_language_codes:
        user_lemma_subquery = user_lemma_subquery.where(Lemma.language_code.in_(visible_language_codes))
    return query.where(Concept.id.in_(user_lemma_subquery))


def apply_learning_status_filter(query, learning_status_list: Optional[List[str]], user_id: Optional[int], visible_language_codes: Optional[List[str]]):
    """Apply learning_status filter to concept query.

    Optimization: If learning_status_list is None or empty, return query unchanged (skip join).
    Otherwise, filters concepts based on user_lemma_script status:
    - "new": concepts that have NO user_lemma_script for this user in the learning/visible language
    - "due": concepts with lemmas that have user_lemma_script with next_review_at < current_time
    - "practiced": concepts with lemmas that have user_lemma_script with leitner_bin in [1, graduation_bin)
    - "graduated": concepts with lemmas that have user_lemma_script with leitner_bin >= graduation_bin

    Uses OR logic - include concept if any lemma matches any selected status.
    """
    if not learning_status_list or len(learning_status_list) == 0:
        # All statuses selected - skip join
        return query

    if user_id is None:
        # Cannot filter by status without user_id
        return query

    current_time = datetime.utcnow()
    graduation_bin = get_leitner_graduation_bin()

    # Build subqueries for each status and combine with OR
    status_conditions = []

    if 'new' in learning_status_list:
        # New = concepts that have NO user_lemma_script for this user in the learning/visible language
        status_conditions.append(Concept.id.in_(_new_concepts_subquery(user_id, visible_language_codes)))

    if 'due' in learning_status_list:
        # Concepts with lemmas that have user_lemma_script with next_review_at < current_time
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        due_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.next_review_at.isnot(None),
                    UserLemmaScript.next_review_at <= current_time
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            due_subquery = due_subquery.where(Lemma.language_code.in_(visible_language_codes))

        status_conditions.append(Concept.id.in_(due_subquery))

    if 'practiced' in learning_status_list:
        # Concepts with lemmas that have user_lemma_script below graduation bin.
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        practiced_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin >= 1,
                    UserLemmaScript.leitner_bin < graduation_bin
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            practiced_subquery = practiced_subquery.where(Lemma.language_code.in_(visible_language_codes))

        status_conditions.append(Concept.id.in_(practiced_subquery))

    if 'graduated' in learning_status_list:
        # Concepts with lemmas that have user_lemma_script in graduated bins.
        default_text_subquery = build_default_script_text_subquery(visible_language_codes)
        graduated_subquery = (
            select(Lemma.concept_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.user_id == user_id,
                    UserLemmaScript.leitner_bin >= graduation_bin
                )
            )
            .join(
                default_text_subquery,
                default_text_subquery.c.lemma_id == Lemma.id,
            )
            .distinct()
        )
        if visible_language_codes:
            graduated_subquery = graduated_subquery.where(Lemma.language_code.in_(visible_language_codes))

        status_conditions.append(Concept.id.in_(graduated_subquery))

    if not status_conditions:
        return query

    # Combine all conditions with OR
    combined_condition = or_(*status_conditions)
    return query.where(combined_condition)
