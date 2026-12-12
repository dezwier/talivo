"""SQLModel queries and predicates for grammar_breakdown prefill candidate selection."""

from __future__ import annotations

from typing import Any

from sqlalchemy import exists, false, func, or_, select, true, tuple_
from sqlmodel import Session

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.exercise import Exercise
from app.models.grammar_breakdown import GrammarBreakdown
from app.models.language import Language
from app.models.lemma import Lemma
from app.models.lesson import Lesson
from app.models.topic import Topic
from app.models.user import User
from app.models.user_lemma_script import UserLemmaScript
from app.services.ai_model_service import current_model
from app.services.filter_service.queries import concept_dictionary_visible_for_user
from app.services.grammar_breakdown_service.service import (
    lemma_entry_kind_str,
    stored_breakdown_explanation_is_valid,
)
from app.services.grammar_breakdown_service.visibility import newest_text_clause
from app.services.prompt_service import LANGUAGE_CODE_TO_NAME


def _pair_user_counts(session: Session) -> dict[tuple[str, str], int]:
    """
    Distinct users per (lang_learning, lang_native) with at least one dictionary-visible lemma in the
    learning language (same rules as dictionary filter); learning != native.
    """
    stmt = (
        select(
            func.lower(User.lang_learning),
            func.lower(User.lang_native),
            func.count(func.distinct(User.id)),
        )
        .select_from(User)
        .join(Lemma, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .join(Concept, Lemma.concept_id == Concept.id)
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .group_by(func.lower(User.lang_learning), func.lower(User.lang_native))
    )
    out: dict[tuple[str, str], int] = {}
    for row in session.exec(stmt).all():
        t, n, c = row[0], row[1], row[2]
        if not t or not n:
            continue
        out[(str(t).strip().lower(), str(n).strip().lower())] = int(c or 0)
    return out


def _public_pair_user_counts(session: Session) -> dict[tuple[str, str], int]:
    """
    Distinct users per (target, explain) pair for public-deck enrichment.
    Only learning -> native is allowed (same orientation as direct dictionary candidates).
    """
    learning = func.lower(func.trim(User.lang_learning))
    native = func.lower(func.trim(User.lang_native))

    stmt = (
        select(
            learning.label("target"),
            native.label("explain"),
            func.count(func.distinct(User.id)),
        )
        .select_from(User)
        .where(User.lang_learning.isnot(None))
        .where(func.trim(User.lang_learning) != "")
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(learning != native)
        .group_by(learning, native)
    )

    out: dict[tuple[str, str], int] = {}
    for target_raw, explain_raw, cnt in session.exec(stmt).all():
        target = str(target_raw or "").strip().lower()
        explain = str(explain_raw or "").strip().lower()
        if not target or not explain or target == explain:
            continue
        out[(target, explain)] = int(cnt or 0)
    return out


def _lesson_counts_by_lemma_native(session: Session) -> dict[tuple[int, str], int]:
    """Lesson counts from exercises (user_lemma_script); used as priority weight only."""
    stmt = (
        select(
            Lemma.id,
            func.lower(User.lang_native),
            func.count(func.distinct(Lesson.id)),
        )
        .select_from(Lesson)
        .join(User, Lesson.user_id == User.id)
        .join(Exercise, Exercise.lesson_id == Lesson.id)
        .join(UserLemmaScript, Exercise.user_lemma_script_id == UserLemmaScript.id)
        .join(Lemma, UserLemmaScript.lemma_id == Lemma.id)
        .where(func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .where(func.lower(Lesson.learning_language) == func.lower(Lemma.language_code))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .group_by(Lemma.id, func.lower(User.lang_native))
    )
    out: dict[tuple[int, str], int] = {}
    for lemma_id, native_l, cnt in session.exec(stmt).all():
        if lemma_id is None:
            continue
        nk = str(native_l or "").strip().lower()
        if not nk:
            continue
        out[(int(lemma_id), nk)] = int(cnt or 0)
    return out


def _native_language_supported(session: Session, native_code: str) -> bool:
    n = native_code.strip().lower()
    stmt = select(Language.code).where(func.lower(Language.code) == n).limit(1)
    return session.exec(stmt).first() is not None


def _invalid_breakdown_pairs_accessible(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
) -> set[tuple[int, str]]:
    """
    (lemma_id, native_lower) where a grammar_breakdown row exists for the user's native language but the
    stored payload is not valid per get_existing_breakdown, and the lemma is dictionary-visible to that user.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return set()

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return set()

    stmt = (
        select(
            GrammarBreakdown,
            Lemma.language_code,
            Lemma.entry_kind,
            func.lower(func.trim(User.lang_native)),
        )
        .select_from(GrammarBreakdown)
        .join(Lemma, GrammarBreakdown.lemma_id == Lemma.id)
        .join(Concept, Lemma.concept_id == Concept.id)
        .join(User, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(func.lower(GrammarBreakdown.explanation_language_code) == func.lower(User.lang_native))
        .where(GrammarBreakdown.model == current_model("text"))
    )

    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    seen_gb_ids: set[int] = set()
    invalid: set[tuple[int, str]] = set()

    for row in session.exec(stmt).all():
        gb, lemma_lang_raw, entry_kind_raw, native_raw = row[0], row[1], row[2], row[3]
        if gb.id is not None and gb.id in seen_gb_ids:
            continue
        if gb.id is not None:
            seen_gb_ids.add(gb.id)

        native = str(native_raw or "").strip().lower()
        target = str(lemma_lang_raw or "").strip().lower()
        if not target or not native:
            continue
        if (target, native) not in eligible_pairs:
            continue
        if native == target:
            continue
        if not native_ok(native):
            continue
        if stored_breakdown_explanation_is_valid(
            gb.explanation or "",
            lemma_entry_kind_str(entry_kind_raw),
        ):
            continue
        invalid.add((int(gb.lemma_id), native))

    return invalid


def _row_needs_grammar_breakdown(
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> Any:
    """
    SQL predicate: user–lemma row needs a usable cache — no DB row, or (lemma, native) has an invalid row.
    Aligns with GET /grammar-breakdown/.../exists.
    """
    no_row = ~exists(
        select(1)
        .select_from(GrammarBreakdown)
        .where(
            GrammarBreakdown.lemma_id == Lemma.id,
            func.lower(GrammarBreakdown.explanation_language_code) == func.lower(User.lang_native),
            GrammarBreakdown.model == current_model("text"),
        )
    )
    if not invalid_breakdown_pairs:
        return no_row
    return or_(
        no_row,
        tuple_(Lemma.id, func.lower(func.trim(User.lang_native))).in_(
            list(invalid_breakdown_pairs),
        ),
    )


def _fetch_missing_candidates(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> list[tuple[int, str, str]]:
    """
    Missing usable grammar_breakdown for dictionary-visible lemmas: user's language pair matches the lemma
    language, target != native, pair is in pair_user_counts, and there is no valid cached breakdown.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return []

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return []

    needs_breakdown = _row_needs_grammar_breakdown(invalid_breakdown_pairs)

    stmt = (
        select(Lemma.id, Lemma.language_code, func.lower(func.trim(User.lang_native)))
        .select_from(User)
        .join(Lemma, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .join(Concept, Lemma.concept_id == Concept.id)
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(needs_breakdown)
        .where(newest_text_clause())  # else the notes would not be shown: the lemma goes first
        .distinct()
    )

    rows = list(session.exec(stmt).all())
    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    out: list[tuple[int, str, str]] = []
    seen: set[tuple[int, str]] = set()

    for lemma_id_raw, lang_code, native_raw in rows:
        if lemma_id_raw is None:
            continue
        lemma_id = int(lemma_id_raw)
        target = str(lang_code or "").strip().lower()
        native = str(native_raw or "").strip().lower()
        if not target or not native:
            continue
        if (target, native) not in eligible_pairs:
            continue
        if native == target:
            continue
        if not native_ok(native):
            continue
        key = (lemma_id, native)
        if key in seen:
            continue
        seen.add(key)
        out.append((lemma_id, target, native))

    return out


def _fetch_public_deck_candidates(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> list[tuple[int, str, str]]:
    """
    Lowest-priority enrichment source: public-topic lemmas for learning->native only,
    aggregated cohort-wide by pair_user_counts.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return []

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return []

    learning = func.lower(func.trim(User.lang_learning))
    native = func.lower(func.trim(User.lang_native))

    public_needs_breakdown_learning = or_(
        ~exists(
            select(1)
            .select_from(GrammarBreakdown)
            .where(
                GrammarBreakdown.lemma_id == Lemma.id,
                func.lower(GrammarBreakdown.explanation_language_code) == native,
                GrammarBreakdown.model == current_model("text"),
            )
        ),
        tuple_(Lemma.id, native).in_(list(invalid_breakdown_pairs)) if invalid_breakdown_pairs else false(),
    )
    public_rows = (
        select(
            Lemma.id,
            func.lower(Lemma.language_code),
            native,
        )
        .select_from(Lemma)
        .join(Concept, Lemma.concept_id == Concept.id)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .join(User, true())
        .where(Topic.visibility == TopicVisibility.PUBLIC.value)
        .where(User.lang_learning.isnot(None))
        .where(func.trim(User.lang_learning) != "")
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(learning != native)
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(func.lower(Lemma.language_code) == learning)
        .where(public_needs_breakdown_learning)
        .where(newest_text_clause())
        .distinct()
    )

    rows = list(session.exec(public_rows).all())
    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    out: list[tuple[int, str, str]] = []
    seen: set[tuple[int, str]] = set()
    for lemma_id_raw, target_raw, explain_raw in rows:
        if lemma_id_raw is None:
            continue
        lemma_id = int(lemma_id_raw)
        target = str(target_raw or "").strip().lower()
        explain = str(explain_raw or "").strip().lower()
        if not target or not explain or target == explain:
            continue
        if (target, explain) not in eligible_pairs:
            continue
        if not native_ok(explain):
            continue
        key = (lemma_id, explain)
        if key in seen:
            continue
        seen.add(key)
        out.append((lemma_id, target, explain))

    return out


def _lemma_and_card_counts_missing_by_combo(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> tuple[list[tuple[str, str, int, int]], int, int]:
    """
    For each (target, native), count (1) distinct lemmas without usable grammar_breakdown and (2) user–lemma
    pairs (dictionary-visible rows) for those lemmas. Summed cohort-wide. Distinct lemmas vs pairs diverges when
    many users can see the same lemma.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return [], 0, 0

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return [], 0, 0

    needs_breakdown = _row_needs_grammar_breakdown(invalid_breakdown_pairs)

    stmt = (
        select(
            func.lower(Lemma.language_code),
            func.lower(func.trim(User.lang_native)),
            func.count(func.distinct(Lemma.id)),
            func.count(User.id),
        )
        .select_from(User)
        .join(Lemma, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .join(Concept, Lemma.concept_id == Concept.id)
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(needs_breakdown)
        .group_by(func.lower(Lemma.language_code), func.lower(func.trim(User.lang_native)))
    )

    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    rows_out: list[tuple[str, str, int, int]] = []
    for raw in session.exec(stmt).all():
        t_raw, n_raw, n_lem, n_cards = raw[0], raw[1], raw[2], raw[3]
        target = str(t_raw or "").strip().lower()
        native = str(n_raw or "").strip().lower()
        if not target or not native:
            continue
        if (target, native) not in eligible_pairs:
            continue
        if native == target:
            continue
        if not native_ok(native):
            continue
        rows_out.append(
            (target, native, int(n_lem or 0), int(n_cards or 0)),
        )

    rows_out.sort(key=lambda r: (-r[3], -r[2], r[0], r[1]))
    tot_lem = sum(r[2] for r in rows_out)
    tot_cards = sum(r[3] for r in rows_out)
    return rows_out, tot_lem, tot_cards
