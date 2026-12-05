"""Per-language counters behind the three CEFR progress tracks."""

from typing import Optional

from sqlmodel import Session, select

from app.models.models import (
    AiConversation,
    AiMessage,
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
