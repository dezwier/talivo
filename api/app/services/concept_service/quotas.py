"""
Per-user quota helpers (concepts/day, exports/week, grammar breakdowns/day).

All counters use naive UTC `created_at` columns so server-time is authoritative;
the user's timezone only chooses which calendar day or ISO week the count
applies to. Logging helpers do not commit — the surrounding endpoint or
service does.
"""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.core.config import ADMIN_EFFECTIVE_DAILY_QUOTA
from app.services.platform_config import PlatformConfigKey, get_int
from app.models.models import (
    AiImageCaptionUsageLog,
    ConceptCreationLog,
    FlashcardExportLog,
    GrammarBreakdownUsageLog,
)

from .time_windows import user_this_week_utc_range, user_today_utc_range


def get_daily_concept_limit(is_subscriber: bool) -> int:
    """Return max concepts a user can create per day."""
    return (
        get_int(PlatformConfigKey.DAILY_LIMIT_SUBSCRIBER)
        if is_subscriber
        else get_int(PlatformConfigKey.DAILY_LIMIT_FREE)
    )


def log_concept_creation_for_quota(session: Session, user_id: int) -> None:
    """Log one card/concept creation for daily quota. Caller must commit."""
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    session.add(ConceptCreationLog(user_id=user_id, created_at=now_utc))


def get_daily_concept_creation_count(
    session: Session,
    user_id: int,
    timezone_str: Optional[str] = None,
) -> int:
    """Count concepts created by user "today" in their timezone."""
    start_naive, end_naive = user_today_utc_range(timezone_str)
    count = session.exec(
        select(func.count(ConceptCreationLog.id)).where(
            ConceptCreationLog.user_id == user_id,
            ConceptCreationLog.created_at >= start_naive,
            ConceptCreationLog.created_at < end_naive,
        )
    ).one()
    return count or 0


def get_weekly_export_count(
    session: Session,
    user_id: int,
    timezone_str: Optional[str] = None,
) -> int:
    """Count flashcard exports by user this ISO week (in their timezone)."""
    start_naive, end_naive = user_this_week_utc_range(timezone_str)
    count = session.exec(
        select(func.count(FlashcardExportLog.id)).where(
            FlashcardExportLog.user_id == user_id,
            FlashcardExportLog.created_at >= start_naive,
            FlashcardExportLog.created_at < end_naive,
        )
    ).one()
    return count or 0


def get_weekly_export_limit(
    is_subscriber: bool, *, is_admin: bool = False
) -> Optional[int]:
    """Max exports per week. ``None`` means unlimited (subscribers, admins)."""
    if is_admin or is_subscriber:
        return None
    return get_int(PlatformConfigKey.WEEKLY_EXPORT_LIMIT_FREE)


def log_flashcard_export(session: Session, user_id: int) -> None:
    """Log one flashcard export for weekly quota. Caller must commit."""
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    session.add(FlashcardExportLog(user_id=user_id, created_at=now_utc))


def get_daily_grammar_breakdown_limit(
    is_subscriber: bool, *, is_admin: bool = False
) -> int:
    """Return max grammar breakdowns a user can request per day (admins: unlimited)."""
    if is_admin:
        return ADMIN_EFFECTIVE_DAILY_QUOTA
    return (
        get_int(PlatformConfigKey.GRAMMAR_BREAKDOWN_LIMIT_SUBSCRIBER)
        if is_subscriber
        else get_int(PlatformConfigKey.GRAMMAR_BREAKDOWN_LIMIT_FREE)
    )


def get_daily_grammar_breakdown_count(
    session: Session,
    user_id: int,
    timezone_str: Optional[str] = None,
) -> int:
    """Count grammar breakdown requests by user today in their timezone."""
    start_naive, end_naive = user_today_utc_range(timezone_str)
    count = session.exec(
        select(func.count(GrammarBreakdownUsageLog.id)).where(
            GrammarBreakdownUsageLog.user_id == user_id,
            GrammarBreakdownUsageLog.created_at >= start_naive,
            GrammarBreakdownUsageLog.created_at < end_naive,
        )
    ).one()
    return count or 0


def log_grammar_breakdown_for_quota(session: Session, user_id: int) -> None:
    """Log one grammar breakdown request for daily quota. Caller must commit."""
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    session.add(GrammarBreakdownUsageLog(user_id=user_id, created_at=now_utc))


def get_daily_ai_image_caption_limit(
    is_subscriber: bool, *, is_admin: bool = False
) -> int:
    """Return max AI image/caption generations per day (admins: unlimited)."""
    if is_admin:
        return ADMIN_EFFECTIVE_DAILY_QUOTA
    return (
        get_int(PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER)
        if is_subscriber
        else get_int(PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_FREE)
    )


def get_daily_ai_image_caption_count(
    session: Session,
    user_id: int,
    timezone_str: Optional[str] = None,
) -> int:
    """Count AI image/caption requests by user today in their timezone."""
    start_naive, end_naive = user_today_utc_range(timezone_str)
    count = session.exec(
        select(func.count(AiImageCaptionUsageLog.id)).where(
            AiImageCaptionUsageLog.user_id == user_id,
            AiImageCaptionUsageLog.created_at >= start_naive,
            AiImageCaptionUsageLog.created_at < end_naive,
        )
    ).one()
    return count or 0


def log_ai_image_caption_for_quota(
    session: Session, user_id: int, *, units: int = 1
) -> None:
    """Log AI image/caption usage for daily quota. Caller must commit."""
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    for _ in range(max(0, units)):
        session.add(AiImageCaptionUsageLog(user_id=user_id, created_at=now_utc))
