"""Per-language counters behind the three CEFR progress tracks."""

from typing import Optional

from sqlmodel import Session, func, select

from app.models.models import (
    AiConversation,
    AiMessage,
    GrammarCatalog,
    GrammarQuestion,
    UserGrammarQuestion,
)
from app.schemas.filter import FilterConfig
from app.services.filter_service.queries import build_filtered_query
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.platform_config import get_leitner_graduation_bin
from app.services.user_lemma_stats_service.summary_queries import (
    query_unique_words_per_language,
)

ROLE_USER = "user"


def credited_communication_words(
    word_count: Optional[int],
    correct_word_count: Optional[int],
) -> int:
    """Words a sent message contributes to the communication track.

    Today every sent word counts. Once messages are assessed, writing
    ``correct_word_count`` limits the credit to correct words in correct
    phrases without touching callers.
    """
    if correct_word_count is not None:
        return max(0, int(correct_word_count))
    return max(0, int(word_count or 0))


def _scalar(row) -> int:
    if row is None:
        return 0
    if isinstance(row, (int, float)):
        return int(row)
    return int(row[0] or 0)


def count_mastered_words(
    session: Session,
    *,
    user_id: int,
    language_code: str,
) -> int:
    """Distinct words across the user's graduated lemmas in ``language_code``.

    Same definition as the profile ``unique_words_count`` metric, but for the
    whole language: no topic or card filters are applied.
    """
    filter_config = FilterConfig(user_id=user_id, visible_languages=language_code)
    concept_query = build_filtered_query(filter_config)
    filtered_concept_ids = select(concept_query.subquery().c.id)
    counts = query_unique_words_per_language(
        session,
        user_id=user_id,
        filtered_concept_ids=filtered_concept_ids,
        visible_language_codes=[language_code],
        default_text_subquery=build_default_script_text_subquery([language_code]),
        bin_min=get_leitner_graduation_bin(),
    )
    return int(counts.get(language_code, 0))


def count_successful_quiz_attempts(
    session: Session,
    *,
    user_id: int,
    language_code: str,
) -> int:
    """Successful grammar quiz attempts for articles in ``language_code``.

    Attempts, not distinct questions: article quiz banks are far smaller than
    the per-level target.
    """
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
        )
    ).first()
    return _scalar(row)


def count_communication_words(
    session: Session,
    *,
    user_id: int,
    language_code: str,
) -> int:
    """Credited words the user wrote or spoke in ``language_code`` threads."""
    rows = session.exec(
        select(AiMessage.word_count, AiMessage.correct_word_count)
        .select_from(AiMessage)
        .join(AiConversation, AiConversation.id == AiMessage.conversation_id)
        .where(
            AiConversation.user_id == user_id,
            AiConversation.language_code == language_code,
            AiMessage.role == ROLE_USER,
        )
    ).all()
    return sum(
        credited_communication_words(word_count, correct_word_count)
        for word_count, correct_word_count in rows
    )
