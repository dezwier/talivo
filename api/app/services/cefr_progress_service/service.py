"""Assemble skill XP tracks and overall CEFR for one user and language."""

from sqlmodel import Session

from app.schemas.cefr_progress import (
    CefrProgressResponse,
    OverallCefrProgress,
    SkillXpProgress,
)
from app.services.cefr_progress_service.milestones import build_overall_cefr
from app.services.cefr_progress_service.thresholds import (
    TRACK_COMMUNICATION,
    TRACK_THEORY,
    TRACK_VOCABULARY,
)
from app.services.cefr_progress_service.xp_curve import xp_progress_parts
from app.services.cefr_progress_service.xp_store import (
    ensure_xp_initialized,
    get_skill_xp_map,
)


def build_skill_progress(kind: str, xp: int) -> SkillXpProgress:
    level, total, into, remaining = xp_progress_parts(xp)
    return SkillXpProgress(
        kind=kind,
        xp=total,
        level=level,
        xp_into_level=into,
        xp_to_next=remaining,
    )


def build_cefr_progress_response(
    session: Session,
    *,
    user_id: int,
    language_code: str,
) -> CefrProgressResponse:
    """XP tracks plus overall CEFR for one language.

    An empty ``language_code`` yields zeroed tracks rather than an error.
    """
    code = (language_code or "").strip().lower()
    if not code:
        empty = build_skill_progress
        return CefrProgressResponse(
            language_code="",
            cefr=OverallCefrProgress(level=None, next_level="A1", milestones=[]),
            vocabulary=empty(TRACK_VOCABULARY, 0),
            theory=empty(TRACK_THEORY, 0),
            communication=empty(TRACK_COMMUNICATION, 0),
        )
    ensure_xp_initialized(session, user_id=user_id, language_code=code)
    amounts = get_skill_xp_map(session, user_id=user_id, language_code=code)
    cefr = build_overall_cefr(session, user_id=user_id, language_code=code)
    session.commit()
    return CefrProgressResponse(
        language_code=code,
        cefr=cefr,
        vocabulary=build_skill_progress(
            TRACK_VOCABULARY, amounts.get(TRACK_VOCABULARY, 0)
        ),
        theory=build_skill_progress(TRACK_THEORY, amounts.get(TRACK_THEORY, 0)),
        communication=build_skill_progress(
            TRACK_COMMUNICATION, amounts.get(TRACK_COMMUNICATION, 0)
        ),
    )
