"""
Lesson generation service for creating lessons with concepts and lemmas.
"""
import logging
import random
from datetime import datetime
from typing import Optional, Set

from sqlalchemy import and_, func, or_
from sqlmodel import Session, select

from app.core.exceptions import NotFoundError, ValidationError
from app.models.models import (
    Concept,
    LanguageScript,
    Lemma,
    LemmaScript,
    Script,
    User,
    UserLemmaScript,
)
from app.schemas.filter import FilterConfig
from app.schemas.lemma import (
    ConceptWithLemmas,
    LemmaResponse,
    LemmaWordData,
    NewCardsResponse,
)
from app.services.ai_model_service import user_model_order
from app.services.concept_service.pack_order import pack_keys
from app.services.audio_service import get_lemma_audio_url
from app.services.filter_service.queries import (
    build_filtered_query,
    count_filtered_concepts,
)
from app.services.grammar_breakdown_service.service import (
    batch_cached_breakdown_responses_for_dictionary,
)
from app.services.image_service.versions import concept_image_urls
from app.services.learning_status_service import parse_selected_learning_statuses
from app.services.lemma_service.script import (
    build_default_script_text_subquery,
    get_default_script_texts_for_lemmas,
)
from app.services.lemma_service.service import validate_language_codes
from app.services.lemma_service.versions import apply_versions
from app.services.notification_service.due_cards_count import get_due_cards_count  # noqa: F401
from app.services.platform_config import get_leitner_graduation_bin
from app.utils.text_utils import ensure_capitalized

logger = logging.getLogger(__name__)


def _lemma_word_data(lemma: Lemma) -> Optional[LemmaWordData]:
    word = getattr(lemma, "word_features", None)
    if word is None:
        return None
    return LemmaWordData.model_validate(word, from_attributes=True)


def _concept_ids_studied_in_other_languages(
    session: Session,
    user_id: int,
    learning_language_code: str,
    concept_ids: Set[int],
) -> Set[int]:
    """Concept IDs with real user progress on a lemma in any language other than learning."""
    if not concept_ids:
        return set()
    rows = session.exec(
        select(Lemma.concept_id)
        .distinct()
        .join(UserLemmaScript, UserLemmaScript.lemma_id == Lemma.id)
        .where(
            Lemma.concept_id.in_(concept_ids),  # type: ignore[attr-defined]
            Lemma.language_code != learning_language_code,
            UserLemmaScript.user_id == user_id,
            or_(
                UserLemmaScript.leitner_bin > 0,
                UserLemmaScript.last_review_time.isnot(None),  # type: ignore[attr-defined]
            ),
        )
    ).all()
    return {int(row) for row in rows if row is not None}


_NO_PACK_KEY = 2**62  # after every card that has a place in a pack


def _prioritize_units_by_script_order_slice(
    learning_units: list[dict],
    max_n: int,
    script_learning_order_by_id: dict[int, int],
    pack_key_by_concept: Optional[dict[int, int]] = None,
) -> list[dict]:
    """Pick up to max_n units: lower script learning_order first; within a bucket the cards
    of vocab packs in pack order, then the rest at random."""
    pack_key_by_concept = pack_key_by_concept or {}
    fallback_learning_order = 2_147_483_647
    units_by_learning_order: dict[int, list[dict]] = {}
    for unit in learning_units:
        script_id = unit["script"].id
        learning_order = script_learning_order_by_id.get(script_id, fallback_learning_order)
        units_by_learning_order.setdefault(learning_order, []).append(unit)

    prioritized_units: list[dict] = []
    for learning_order in sorted(units_by_learning_order):
        group = units_by_learning_order[learning_order]
        random.shuffle(group)
        # Stable sort: placed cards first by their place, the shuffled rest after them.
        group.sort(key=lambda unit: pack_key_by_concept.get(unit["lemma"].concept_id, _NO_PACK_KEY))
        remaining = max_n - len(prioritized_units)
        if remaining <= 0:
            break
        prioritized_units.extend(group[:remaining])

    return prioritized_units


def _prioritize_learning_units_by_script_order(
    learning_units: list[dict],
    max_n: int,
    script_learning_order_by_id: dict[int, int],
    preferred_concept_ids: Optional[Set[int]] = None,
    pack_key_by_concept: Optional[dict[int, int]] = None,
) -> list[dict]:
    """
    Prioritize lemma-script units by script learning order (per language).

    When preferred_concept_ids is set, units for those concepts are chosen before
    the rest (e.g. studied in another language). Lower learning_order buckets are
    selected first within each tier, with randomness within each bucket.
    """
    if preferred_concept_ids:
        preferred_units = [
            unit
            for unit in learning_units
            if unit["lemma"].concept_id in preferred_concept_ids
        ]
        other_units = [
            unit
            for unit in learning_units
            if unit["lemma"].concept_id not in preferred_concept_ids
        ]
        selected = _prioritize_units_by_script_order_slice(
            preferred_units,
            max_n,
            script_learning_order_by_id,
            pack_key_by_concept,
        )
        remaining = max_n - len(selected)
        if remaining > 0:
            selected.extend(
                _prioritize_units_by_script_order_slice(
                    other_units,
                    remaining,
                    script_learning_order_by_id,
                    pack_key_by_concept,
                )
            )
        return selected

    return _prioritize_units_by_script_order_slice(
        learning_units,
        max_n,
        script_learning_order_by_id,
        pack_key_by_concept,
    )


def _subquery_id_column(subquery):
    """Best-effort lookup for concept id column on a subquery."""
    for key in ("id", "concept_id"):
        col = subquery.c.get(key)
        if col is not None:
            return col
    return None


def _count_rows(session: Session, subquery) -> int:
    return int(session.exec(select(func.count()).select_from(subquery)).one() or 0)


def generate_lesson_concepts(
    session: Session,
    user_id: int,
    language: str,  # Learning language
    native_language: Optional[str] = None,  # Native language (optional, will use user's if not provided)
    max_n: Optional[int] = None,  # Randomly select n concepts to return
    filter_config: Optional[FilterConfig] = None,  # Filter configuration
    include_with_user_lemma: bool = False,  # Include concepts that have user progress rows for the user
    include_without_user_lemma: bool = True,  # Include concepts that don't have user progress rows for the user
    concept_id: Optional[int] = None,  # Optional fixed concept ID for single-card lesson
    learning_script_codes: Optional[list[str]] = None,  # Optional script-code filter for learning language
) -> NewCardsResponse:
    """
    Generate lesson concepts based on filters and user progress inclusion criteria.

    Filters concepts using the same parameters as the dictionary endpoint.
    Only returns concepts that have lemmas in both native and learning languages.
    Returns concepts with both learning and native language lemmas coupled together.

    Args:
        session: Database session
        user_id: The user ID (required)
        language: Learning language code (required)
        native_language: Native language code (optional, will use user's native language if not provided)
        max_n: Optional maximum number of concepts to randomly return. If not provided, returns all matching concepts.
        filter_config: FilterConfig object with filter parameters
        include_with_user_lemma: Include concepts that have user progress rows for the user
        include_without_user_lemma: Include concepts that don't have user progress rows for the user

    Returns:
        NewCardsResponse containing concepts with both native and learning language lemmas
    """
    learning_language_code = language.lower()

    # Validate learning language code exists
    validate_language_codes(session, [learning_language_code])

    # Get user to retrieve native language if not provided
    user = session.get(User, user_id)
    if not user:
        raise NotFoundError("User not found")

    # Use provided native_language or fall back to user's native language
    native_language_code = (native_language or user.lang_native).lower()

    # Validate native language code exists
    validate_language_codes(session, [native_language_code])

    # Validate max_n if provided
    if max_n is not None and max_n < 1:
        raise ValidationError("max_n must be >= 1")

    # Validate that at least one inclusion parameter is True
    if not include_with_user_lemma and not include_without_user_lemma:
        raise ValidationError("At least one of include_with_user_lemma or include_without_user_lemma must be True")

    # Set visible_languages to [native_language, learning_language] for filtering
    visible_language_codes = [native_language_code, learning_language_code]

    # Update filter_config with visible_languages if provided
    if filter_config is None:
        filter_config = FilterConfig(user_id=user_id)

    # Override visible_languages in filter_config to use native and learning languages
    filter_config.visible_languages = ",".join(visible_language_codes)

    # Candidate concept IDs stay in SQL; do not materialize the catalog.
    # Skip a separate unfiltered catalog COUNT; hub counters come from Leitner.
    logger.info(
        "generate_lesson_concepts: user_id=%s, language=%s, topic_ids=%s, include_without_topic=%s, include_with_user_lemma=%s, include_without_user_lemma=%s",
        user_id, learning_language_code, filter_config.topic_ids, filter_config.include_without_topic, include_with_user_lemma, include_without_user_lemma
    )

    # Candidate concept IDs stay in SQL; do not materialize the catalog.
    concept_query = build_filtered_query(filter_config)
    filtered_subquery = concept_query.subquery()
    filtered_id_col = _subquery_id_column(filtered_subquery)
    if filtered_id_col is None:
        return NewCardsResponse(
            concepts=[],
            native_language=user.lang_native,
            total_concepts_count=0,
            filtered_concepts_count=0,
            concepts_with_both_languages_count=0,
            concepts_without_cards_count=0,
        )

    filtered_ids_stmt = select(filtered_id_col.label("concept_id")).distinct()
    if concept_id is not None:
        filtered_ids_stmt = filtered_ids_stmt.where(filtered_id_col == concept_id)
    filtered_ids_subquery = filtered_ids_stmt.subquery()
    filtered_concepts_count = _count_rows(session, filtered_ids_subquery)
    if filter_config.card_kinds:
        total_concepts_count = count_filtered_concepts(
            session,
            filter_config.model_copy(update={"card_kinds": None}),
        )
    else:
        total_concepts_count = filtered_concepts_count
    logger.info("After dictionary filtering: %s concepts found", filtered_concepts_count)

    if filtered_concepts_count == 0:
        return NewCardsResponse(
            concepts=[],
            native_language=user.lang_native,
            total_concepts_count=total_concepts_count,
            filtered_concepts_count=filtered_concepts_count,
            concepts_with_both_languages_count=0,
            concepts_without_cards_count=0
        )

    required_language_codes = list(dict.fromkeys(
        [native_language_code, learning_language_code]
    ))
    default_text_subquery = build_default_script_text_subquery(
        required_language_codes
    )
    both_languages_subquery = (
        select(default_text_subquery.c.concept_id)
        .where(
            default_text_subquery.c.concept_id.in_(
                select(filtered_ids_subquery.c.concept_id)
            ),
            default_text_subquery.c.language_code.in_(required_language_codes),
        )
        .group_by(default_text_subquery.c.concept_id)
        .having(
            func.count(func.distinct(default_text_subquery.c.language_code))
            == len(required_language_codes)
        )
        .subquery()
    )
    concepts_with_both_languages_count = _count_rows(session, both_languages_subquery)
    logger.info(
        "Concepts with lemmas in both languages: %s",
        concepts_with_both_languages_count,
    )

    if concepts_with_both_languages_count == 0:
        return NewCardsResponse(
            concepts=[],
            native_language=user.lang_native,
            total_concepts_count=total_concepts_count,
            filtered_concepts_count=filtered_concepts_count,
            concepts_with_both_languages_count=concepts_with_both_languages_count,
            concepts_without_cards_count=0
        )

    both_language_concept_ids = select(both_languages_subquery.c.concept_id)

    # Resolve eligible scripts for this learning language
    script_rows = session.exec(
        select(Script.id, Script.code, Script.name, LanguageScript.learning_order)
        .join(LanguageScript, LanguageScript.script_id == Script.id)
        .where(
            LanguageScript.language_code == learning_language_code,
            Script.show_in_app == True,  # noqa: E712
        )
        .order_by(LanguageScript.learning_order.asc())
    ).all()
    if not script_rows:
        return NewCardsResponse(
            concepts=[],
            native_language=user.lang_native,
            total_concepts_count=total_concepts_count,
            filtered_concepts_count=filtered_concepts_count,
            concepts_with_both_languages_count=concepts_with_both_languages_count,
            concepts_without_cards_count=0,
        )

    script_ids_by_code = {str(row[1]).lower(): int(row[0]) for row in script_rows}
    script_names_by_id = {int(row[0]): str(row[2]) for row in script_rows}
    script_learning_order_by_id = {int(row[0]): int(row[3]) for row in script_rows}
    selected_script_codes = {
        code.strip().lower() for code in (learning_script_codes or []) if str(code).strip()
    }
    if selected_script_codes:
        invalid_codes = sorted(selected_script_codes - set(script_ids_by_code.keys()))
        if invalid_codes:
            logger.info(
                "Ignoring invalid script codes for language %s: %s",
                learning_language_code,
                ", ".join(invalid_codes),
            )
        allowed_script_ids = {
            script_ids_by_code[code]
            for code in selected_script_codes
            if code in script_ids_by_code
        }
        if not allowed_script_ids:
            # If all requested codes were stale/invalid (e.g. language switch), fall back to all scripts.
            allowed_script_ids = {int(row[0]) for row in script_rows}
    else:
        allowed_script_ids = {int(row[0]) for row in script_rows}

    selected_learning_statuses = parse_selected_learning_statuses(
        filter_config.learning_status
    )
    now_for_status_filter = datetime.utcnow()
    graduation_bin = get_leitner_graduation_bin()

    allow_without_user_rows = include_without_user_lemma
    allow_with_user_rows = include_with_user_lemma
    if selected_learning_statuses is not None:
        allow_without_user_rows = include_without_user_lemma and 'new' in selected_learning_statuses
        allow_with_user_rows = include_with_user_lemma and bool(
            {'due', 'practiced', 'graduated'} & selected_learning_statuses
        )

    status_conditions_for_user_rows = []
    if selected_learning_statuses is not None:
        if 'due' in selected_learning_statuses:
            status_conditions_for_user_rows.append(
                and_(
                    UserLemmaScript.next_review_at.isnot(None),  # type: ignore[attr-defined]
                    UserLemmaScript.next_review_at < now_for_status_filter,
                )
            )
        if 'practiced' in selected_learning_statuses:
            practiced_condition = and_(
                UserLemmaScript.leitner_bin >= 1,
                UserLemmaScript.leitner_bin < graduation_bin,
            )
            # Practice and "practiced-only" filters should not include overdue rows.
            if 'due' not in selected_learning_statuses:
                practiced_condition = and_(
                    practiced_condition,
                    or_(
                        UserLemmaScript.next_review_at.is_(None),  # type: ignore[attr-defined]
                        UserLemmaScript.next_review_at >= now_for_status_filter,  # type: ignore[attr-defined]
                    ),
                )
            status_conditions_for_user_rows.append(practiced_condition)
        if 'graduated' in selected_learning_statuses:
            status_conditions_for_user_rows.append(
                UserLemmaScript.leitner_bin >= graduation_bin
            )

    # Build queries for script units with and without user_lemma_script
    learning_units: list[dict] = []
    learning_units_with_user_data: list[tuple[dict, UserLemmaScript]] = []

    if allow_without_user_rows:
        # Treat untouched bin-0 rows as "new" cards too. This keeps shared-topic
        # cards discoverable for recipients even if placeholder rows exist.
        learning_units_query_without = (
            select(Lemma, LemmaScript, Script)
            .join(LemmaScript, LemmaScript.lemma_id == Lemma.id)
            .join(Script, Script.id == LemmaScript.script_id)
            .outerjoin(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.script_id == LemmaScript.script_id,
                    UserLemmaScript.user_id == user_id,
                ),
            )
            .where(
                Lemma.concept_id.in_(both_language_concept_ids),  # type: ignore[attr-defined]
                Lemma.language_code == learning_language_code,
                LemmaScript.script_id.in_(allowed_script_ids),  # type: ignore[attr-defined]
                LemmaScript.text.isnot(None),
                LemmaScript.text != "",
                or_(
                    UserLemmaScript.id.is_(None),  # type: ignore[attr-defined]
                    and_(
                        UserLemmaScript.leitner_bin == 0,
                        UserLemmaScript.last_review_time.is_(None),  # type: ignore[attr-defined]
                        UserLemmaScript.next_review_at.is_(None),  # type: ignore[attr-defined]
                    ),
                ),
            )
        )
        for lemma, lemma_script, script in session.exec(learning_units_query_without).all():
            learning_units.append(
                {
                    "lemma": lemma,
                    "lemma_script": lemma_script,
                    "script": script,
                    "user_lemma_script": None,
                }
            )

    if allow_with_user_rows:
        learning_units_query_with = (
            select(Lemma, LemmaScript, Script, UserLemmaScript)
            .join(LemmaScript, LemmaScript.lemma_id == Lemma.id)
            .join(Script, Script.id == LemmaScript.script_id)
            .join(
                UserLemmaScript,
                and_(
                    UserLemmaScript.lemma_id == Lemma.id,
                    UserLemmaScript.script_id == LemmaScript.script_id,
                    UserLemmaScript.user_id == user_id,
                ),
            )
            .where(
                Lemma.concept_id.in_(both_language_concept_ids),  # type: ignore[attr-defined]
                Lemma.language_code == learning_language_code,
                LemmaScript.script_id.in_(allowed_script_ids),  # type: ignore[attr-defined]
                LemmaScript.text.isnot(None),
                LemmaScript.text != "",
            )
        )
        if status_conditions_for_user_rows:
            learning_units_query_with = learning_units_query_with.where(
                or_(*status_conditions_for_user_rows)
            )
        for lemma, lemma_script, script, user_lemma_script in session.exec(learning_units_query_with).all():
            unit = {
                "lemma": lemma,
                "lemma_script": lemma_script,
                "script": script,
                "user_lemma_script": user_lemma_script,
            }
            learning_units.append(unit)
            learning_units_with_user_data.append((unit, user_lemma_script))

    # Count 3: Concepts matching script-level criteria
    concepts_without_cards_count = len({unit["lemma"].concept_id for unit in learning_units})
    logger.info("Concepts matching script-level criteria: %s", concepts_without_cards_count)

    # Initialize due-card metadata
    final_due_concept_ids: list[int] = []
    due_cards_count = 0
    unit_bin_map: dict[tuple[int, int], int] = {}

    if include_with_user_lemma and learning_units_with_user_data:
        current_time = datetime.utcnow()
        due_units: list[tuple[dict, int]] = []
        for unit, user_lemma_script in learning_units_with_user_data:
            lemma = unit["lemma"]
            script = unit["script"]
            unit_key = (lemma.id, script.id)
            unit_bin_map[unit_key] = user_lemma_script.leitner_bin or 0
            next_review_at = user_lemma_script.next_review_at
            if next_review_at is not None and next_review_at < current_time:
                due_units.append((unit, user_lemma_script.leitner_bin or 0))

        # Review: when due status applies, selection must stay overdue-only.
        # Practice (practiced-only): pool is already not-due bins below graduation.
        due_only_requested = (
            selected_learning_statuses is None or "due" in selected_learning_statuses
        )

        if due_only_requested:
            due_cards_count = len(due_units)
            due_unit_dicts = [row[0] for row in due_units]
            cap = max_n if max_n is not None else len(due_unit_dicts)
            selected_units = _prioritize_learning_units_by_script_order(
                learning_units=due_unit_dicts,
                max_n=cap,
                script_learning_order_by_id=script_learning_order_by_id,
            )
            final_due_concept_ids = list({unit["lemma"].concept_id for unit in selected_units})
            learning_units = selected_units
        else:
            if max_n is not None and len(learning_units) > max_n:
                learning_units = random.sample(learning_units, max_n)
    elif max_n is not None and len(learning_units) > max_n:
        if all(unit["user_lemma_script"] is None for unit in learning_units):
            preferred_concept_ids = _concept_ids_studied_in_other_languages(
                session,
                user_id,
                learning_language_code,
                {unit["lemma"].concept_id for unit in learning_units},
            )
            learning_units = _prioritize_learning_units_by_script_order(
                learning_units=learning_units,
                max_n=max_n,
                script_learning_order_by_id=script_learning_order_by_id,
                preferred_concept_ids=preferred_concept_ids,
                pack_key_by_concept=pack_keys(
                    session, {unit["lemma"].concept_id for unit in learning_units}
                ),
            )
        else:
            learning_units = random.sample(learning_units, max_n)

    eligible_concept_ids = list({unit["lemma"].concept_id for unit in learning_units})

    # Get native language lemmas for the selected concepts
    native_default_text_subquery = build_default_script_text_subquery([native_language_code])
    native_lemmas_query = (
        select(Lemma)
        .join(native_default_text_subquery, native_default_text_subquery.c.lemma_id == Lemma.id)
        .where(
            Lemma.concept_id.in_(eligible_concept_ids),  # type: ignore[attr-defined]
            Lemma.language_code == native_language_code,
        )
    )
    native_lemmas = session.exec(native_lemmas_query).all()

    # Create maps for quick lookup
    native_lemma_map = {lemma.concept_id: lemma for lemma in native_lemmas}
    native_default_text_by_lemma_id = get_default_script_texts_for_lemmas(
        session,
        [lemma.id for lemma in native_lemmas if lemma.id is not None],
    )
    selected_concept_ids = set(eligible_concept_ids)
    selected_concepts = []
    if selected_concept_ids:
        selected_concepts = list(
            session.exec(
                select(Concept).where(Concept.id.in_(selected_concept_ids))  # type: ignore[attr-defined]
            ).all()
        )
    concept_map = {concept.id: concept for concept in selected_concepts}
    image_url_by_concept = concept_image_urls(session, concept_map, user_model_order(user, "image"))

    learning_lemma_ids_for_breakdown = [
        unit["lemma"].id for unit in learning_units if unit["lemma"].id is not None
    ]
    breakdown_by_lemma_id = batch_cached_breakdown_responses_for_dictionary(
        session, learning_lemma_ids_for_breakdown, native_language_code, user_model_order(user, "text"),
    )

    # Build response - each item is a concept + learning script unit with both language sides
    concept_responses = []
    for unit in learning_units:
        learning_lemma = unit["lemma"]
        learning_lemma_script = unit["lemma_script"]
        learning_script = unit["script"]
        unit_key = (learning_lemma.id, learning_script.id)

        # Create learning language lemma response
        learning_lemma_response = LemmaResponse(
            id=learning_lemma.id,
            concept_id=learning_lemma.concept_id,
            language_code=learning_lemma.language_code,
            translation=ensure_capitalized(learning_lemma_script.text),
            description=learning_lemma.description,
            ipa=learning_lemma.ipa,
            notes=learning_lemma.notes,
            audio_path=(
                get_lemma_audio_url(learning_lemma.id, version=learning_lemma.audio_mtime)
                if learning_lemma.id is not None
                else None
            ),
            entry_kind=learning_lemma.entry_kind,
            lemma_word=_lemma_word_data(learning_lemma),
            grammar_breakdown=breakdown_by_lemma_id.get(learning_lemma.id)
            if learning_lemma.id is not None
            else None,
            script_id=learning_script.id,
            script_code=learning_script.code,
            script_name=script_names_by_id.get(learning_script.id),
            learning_font_size=float(learning_script.learning_font_size),
            language_script_count=len(script_rows),
            user_lemma_script_id=unit["user_lemma_script"].id if unit["user_lemma_script"] is not None else None,
        )

        # Get native language lemma (should always exist since we filtered for both languages)
        native_lemma = native_lemma_map.get(learning_lemma.concept_id)
        native_lemma_response = None
        if native_lemma:
            native_translation = native_default_text_by_lemma_id.get(native_lemma.id, "")
            native_lemma_response = LemmaResponse(
                id=native_lemma.id,
                concept_id=native_lemma.concept_id,
                language_code=native_lemma.language_code,
                translation=ensure_capitalized(native_translation),
                description=native_lemma.description,
                ipa=native_lemma.ipa,
                notes=native_lemma.notes,
                audio_path=(
                    get_lemma_audio_url(native_lemma.id, version=native_lemma.audio_mtime)
                    if native_lemma.id is not None
                    else None
                ),
                entry_kind=native_lemma.entry_kind,
                lemma_word=_lemma_word_data(native_lemma),
            )
        image_url = image_url_by_concept.get(learning_lemma.concept_id)  # the user's image model

        # Include script-level leitner bin for review exercise selection.
        leitner_bin = unit_bin_map.get(unit_key)

        concept_responses.append(
            ConceptWithLemmas(
                concept_id=learning_lemma.concept_id,
                learning_lemma=learning_lemma_response,
                native_lemma=native_lemma_response,
                image_url=image_url,
                leitner_bin=leitner_bin,
            )
        )

    lemma_rows = [r for c in concept_responses for r in (c.learning_lemma, c.native_lemma)]
    apply_versions(session, lemma_rows, user_model_order(user, "text"))  # the user's text model
    return NewCardsResponse(
        concepts=concept_responses,
        native_language=user.lang_native,
        total_concepts_count=total_concepts_count,
        filtered_concepts_count=filtered_concepts_count,
        concepts_with_both_languages_count=concepts_with_both_languages_count,
        concepts_without_cards_count=concepts_without_cards_count,
        due_concept_ids=final_due_concept_ids if final_due_concept_ids else None,
        due_cards_count=due_cards_count
    )
