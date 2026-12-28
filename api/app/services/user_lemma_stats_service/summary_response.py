"""Response assembly for user lemma stats summary endpoints."""

from sqlmodel import Session, select

from app.models.models import User
from app.schemas.filter import StatsSummaryRequest
from app.schemas.user_lemma_script import LanguageStat, SummaryStatsResponse
from app.services.filter_service.queries import build_filtered_query, get_visible_language_codes
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.platform_config import get_leitner_graduation_bin
from app.services.user_lemma_stats_service.summary_queries import (
    CardsMadeStrategy,
    query_cards_made_global,
    query_cards_made_per_language,
    query_graduated_per_language,
    query_lemma_exercise_stats_per_language,
    query_lesson_counts_per_language,
    query_unique_words_per_language,
)
from app.services.user_lemma_stats_service.summary_subjects import add_phrases, add_symbols_and_rules


def build_summary_stats_response(
    session: Session,
    *,
    user_id: int,
    request: StatsSummaryRequest,
    cards_made: CardsMadeStrategy,
) -> SummaryStatsResponse:
    """Assemble a :class:`SummaryStatsResponse` for one user.

    Two callers (public + authenticated) used to duplicate this whole pipeline
    inline; the only behavioral difference is the cards-made strategy and the
    set of languages included in the response (see :class:`CardsMadeStrategy`).
    """
    request.filter_config.user_id = user_id
    owner = session.get(User, user_id)  # the packs as their learning language orders them
    request.filter_config.learning_language = owner.lang_learning if owner is not None else None
    visible_language_codes = get_visible_language_codes(request.filter_config)

    def _with_subjects(stats: list[LanguageStat]) -> list[LanguageStat]:
        # Phrases first: a row added for them then gets its symbols and rules too.
        stats = add_phrases(
            session, user_id=user_id, stats=stats, visible_language_codes=visible_language_codes
        )
        return add_symbols_and_rules(
            session, user_id=user_id, stats=stats, visible_language_codes=visible_language_codes
        )

    concept_query = build_filtered_query(request.filter_config)
    filtered_concept_ids = select(concept_query.subquery().c.id)
    default_text_subquery = build_default_script_text_subquery(
        visible_language_codes or None
    )

    stats_results = query_lemma_exercise_stats_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
    )
    language_codes_from_stats = [row.language_code for row in stats_results]
    graduation_bin = get_leitner_graduation_bin()
    unique_learning_words_map = query_unique_words_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
        bin_min=1,
    )
    unique_words_map = query_unique_words_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
        bin_min=graduation_bin,
    )
    lesson_counts_map = query_lesson_counts_per_language(
        session,
        user_id=user_id,
        language_codes=list(
            set(language_codes_from_stats)
            | set(unique_words_map)
            | set(unique_learning_words_map)
        ),
    )
    graduated_map = query_graduated_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
    )

    stats_rows_by_language = {row.language_code: row for row in stats_results}

    if cards_made is CardsMadeStrategy.GLOBAL:
        cards_made_total = query_cards_made_global(session, user_id)
        response_languages: set[str] = set(stats_rows_by_language.keys())
        response_languages.update(unique_words_map.keys())
        response_languages.update(unique_learning_words_map.keys())
        language_stats = [
            LanguageStat(
                language_code=language_code,
                lemma_count=int(
                    (
                        stats_rows_by_language[language_code].lemma_count
                        if language_code in stats_rows_by_language
                        else 0
                    )
                    or 0
                ),
                exercise_count=int(
                    (
                        stats_rows_by_language[language_code].exercise_count
                        if language_code in stats_rows_by_language
                        else 0
                    )
                    or 0
                ),
                lesson_count=lesson_counts_map.get(language_code, 0),
                unique_words_count=unique_words_map.get(language_code, 0),
                unique_learning_words_count=unique_learning_words_map.get(
                    language_code, 0
                ),
                cards_made=cards_made_total,
                graduated_count=graduated_map.get(language_code, 0),
            )
            for language_code in sorted(response_languages)
        ]
        return SummaryStatsResponse(language_stats=_with_subjects(language_stats))

    cards_made_map = query_cards_made_per_language(
        session, user_id=user_id, visible_language_codes=visible_language_codes
    )

    response_languages = set(stats_rows_by_language.keys())
    if visible_language_codes:
        response_languages.update(visible_language_codes)
    response_languages.update(cards_made_map.keys())
    response_languages.update(unique_words_map.keys())
    response_languages.update(unique_learning_words_map.keys())

    language_stats = []
    for language_code in sorted(response_languages):
        stats_row = stats_rows_by_language.get(language_code)
        language_stats.append(
            LanguageStat(
                language_code=language_code,
                lemma_count=int((stats_row.lemma_count if stats_row is not None else 0) or 0),
                exercise_count=int(
                    (stats_row.exercise_count if stats_row is not None else 0) or 0
                ),
                lesson_count=lesson_counts_map.get(language_code, 0),
                unique_words_count=unique_words_map.get(language_code, 0),
                unique_learning_words_count=unique_learning_words_map.get(
                    language_code, 0
                ),
                cards_made=cards_made_map.get(language_code, 0),
                graduated_count=graduated_map.get(language_code, 0),
            )
        )
    return SummaryStatsResponse(language_stats=_with_subjects(language_stats))
