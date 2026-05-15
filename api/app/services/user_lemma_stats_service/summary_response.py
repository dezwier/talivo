"""Response assembly for user lemma stats summary endpoints."""

from sqlmodel import Session, select

from app.schemas.filter import StatsSummaryRequest
from app.schemas.user_lemma_script import LanguageStat, SummaryStatsResponse
from app.services.filter_service import build_filtered_query, get_visible_language_codes
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.user_lemma_stats_service.summary_queries import (
    CardsMadeStrategy,
    query_cards_made_global,
    query_cards_made_per_language,
    query_graduated_per_language,
    query_lemma_exercise_stats_per_language,
    query_lesson_counts_per_language,
    query_unique_words_per_language,
)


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
    visible_language_codes = get_visible_language_codes(request.filter_config)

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

    lesson_counts_map = query_lesson_counts_per_language(
        session, user_id=user_id, language_codes=language_codes_from_stats
    )
    unique_words_map = query_unique_words_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
        language_codes=language_codes_from_stats,
    )
    graduated_map = query_graduated_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=visible_language_codes,
        default_text_subquery=default_text_subquery,
    )

    if cards_made is CardsMadeStrategy.GLOBAL:
        cards_made_total = query_cards_made_global(session, user_id)
        language_stats = [
            LanguageStat(
                language_code=row.language_code,
                lemma_count=int(row.lemma_count or 0),
                exercise_count=int(row.exercise_count or 0),
                lesson_count=lesson_counts_map.get(row.language_code, 0),
                unique_words_count=unique_words_map.get(row.language_code, 0),
                cards_made=cards_made_total,
                graduated_count=graduated_map.get(row.language_code, 0),
            )
            for row in stats_results
        ]
        return SummaryStatsResponse(language_stats=language_stats)

    cards_made_map = query_cards_made_per_language(
        session, user_id=user_id, visible_language_codes=visible_language_codes
    )

    stats_rows_by_language = {row.language_code: row for row in stats_results}
    response_languages: set[str] = set(stats_rows_by_language.keys())
    if visible_language_codes:
        response_languages.update(visible_language_codes)
    response_languages.update(cards_made_map.keys())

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
                cards_made=cards_made_map.get(language_code, 0),
                graduated_count=graduated_map.get(language_code, 0),
            )
        )
    return SummaryStatsResponse(language_stats=language_stats)
