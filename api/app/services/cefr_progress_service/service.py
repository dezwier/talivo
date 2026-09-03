"""Assemble the three CEFR progress tracks for one user and language."""

from typing import Dict

from sqlmodel import Session

from app.schemas.cefr_progress import CefrProgressResponse, CefrTrackProgress
from app.services.cefr_progress_service.queries import (
    count_communication_words,
    count_mastered_words,
    count_successful_quiz_attempts,
)
from app.services.cefr_progress_service.thresholds import (
    TRACK_COMMUNICATION,
    TRACK_THEORY,
    TRACK_THRESHOLDS,
    TRACK_VOCABULARY,
    resolve_level,
)


def build_track_progress(kind: str, value: int) -> CefrTrackProgress:
    """Wrap a raw count in its level, next level, and threshold map."""
    thresholds: Dict[str, int] = TRACK_THRESHOLDS[kind]
    level, next_level, next_threshold = resolve_level(value, thresholds)
    return CefrTrackProgress(
        kind=kind,
        value=value,
        level=level,
        next_level=next_level,
        next_threshold=next_threshold,
        thresholds=dict(thresholds),
    )


def build_cefr_progress_response(
    session: Session,
    *,
    user_id: int,
    language_code: str,
) -> CefrProgressResponse:
    """Vocabulary, theory, and communication progress for one language.

    An empty ``language_code`` (user has not picked a learning language yet)
    yields zeroed tracks rather than an error.
    """
    code = (language_code or "").strip().lower()
    if not code:
        return CefrProgressResponse(
            language_code="",
            vocabulary=build_track_progress(TRACK_VOCABULARY, 0),
            theory=build_track_progress(TRACK_THEORY, 0),
            communication=build_track_progress(TRACK_COMMUNICATION, 0),
        )
    return CefrProgressResponse(
        language_code=code,
        vocabulary=build_track_progress(
            TRACK_VOCABULARY,
            count_mastered_words(session, user_id=user_id, language_code=code),
        ),
        theory=build_track_progress(
            TRACK_THEORY,
            count_successful_quiz_attempts(
                session, user_id=user_id, language_code=code
            ),
        ),
        communication=build_track_progress(
            TRACK_COMMUNICATION,
            count_communication_words(session, user_id=user_id, language_code=code),
        ),
    )
