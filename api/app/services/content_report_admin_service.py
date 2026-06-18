"""Admin operations on content_report (list, time series, update)."""
# pylint: disable=no-member,not-callable
from datetime import datetime
from typing import List, Optional, Sequence, Tuple

from sqlalchemy import desc, func, select
from sqlmodel import Session

from app.models.content_report import ContentReport
from app.models.models import Concept, User
from app.services.content_report_service import ALLOWED_REASON_CODES
from app.utils.date_range import parse_range

ALLOWED_REPORT_STATUSES = frozenset({"new", "in_review", "resolved", "dismissed"})
ALLOWED_REPORT_TARGET_TYPES = frozenset({"card", "user"})


def validate_content_report_filters(
    *,
    statuses: Optional[Sequence[str]],
    reason_codes: Optional[Sequence[str]],
    priority_min: Optional[int],
    priority_max: Optional[int],
    report_target_types: Optional[Sequence[str]],
) -> None:
    """Validate admin content-report filter parameters."""
    if statuses:
        for status in statuses:
            if status not in ALLOWED_REPORT_STATUSES:
                raise ValueError(
                    f"invalid status: {status}; allowed: {sorted(ALLOWED_REPORT_STATUSES)}"
                )
    if reason_codes:
        for reason in reason_codes:
            if reason not in ALLOWED_REASON_CODES:
                raise ValueError(
                    f"invalid reason_code: {reason}; allowed: {sorted(ALLOWED_REASON_CODES)}"
                )
    if priority_min is not None and priority_max is not None and priority_min > priority_max:
        raise ValueError("priority_min must be <= priority_max")
    if report_target_types:
        for target_type in report_target_types:
            if target_type not in ALLOWED_REPORT_TARGET_TYPES:
                raise ValueError(
                    "invalid report_target_type: "
                    f"{target_type}; allowed: {sorted(ALLOWED_REPORT_TARGET_TYPES)}"
                )


def _content_report_where(
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    statuses: Optional[Sequence[str]],
    reason_codes: Optional[Sequence[str]],
    priority_min: Optional[int],
    priority_max: Optional[int],
    report_target_types: Optional[Sequence[str]],
) -> List:
    """Build WHERE fragments for ContentReport (date range + optional filters)."""
    start, end = parse_range(from_s, to_s)
    w: List = [ContentReport.created_at >= start, ContentReport.created_at < end]
    if statuses:
        w.append(ContentReport.status.in_(list(statuses)))
    if reason_codes:
        w.append(ContentReport.reason_code.in_(list(reason_codes)))
    if priority_min is not None or priority_max is not None:
        w.append(ContentReport.priority.isnot(None))
    if priority_min is not None:
        w.append(ContentReport.priority >= priority_min)
    if priority_max is not None:
        w.append(ContentReport.priority <= priority_max)
    if report_target_types:
        w.append(ContentReport.report_target_type.in_(list(report_target_types)))
    return w


def list_content_reports_admin(
    session: Session,
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    statuses: Optional[List[str]],
    reason_codes: Optional[List[str]],
    priority_min: Optional[int],
    priority_max: Optional[int],
    skip: int,
    limit: int,
    report_target_types: Optional[List[str]],
) -> Tuple[List[Tuple[ContentReport, str]], int]:
    """
    Paginated list with concept term; sort: priority DESC NULLS LAST, created_at ASC.
    """
    w = _content_report_where(
        from_s=from_s,
        to_s=to_s,
        statuses=statuses,
        reason_codes=reason_codes,
        priority_min=priority_min,
        priority_max=priority_max,
        report_target_types=report_target_types,
    )

    count_stmt = select(func.count(ContentReport.id)).where(*w)
    raw_total = session.scalar(count_stmt)
    total = int(raw_total) if raw_total is not None else 0

    stmt_base = (
        select(ContentReport, Concept.term, User.username)
        .join(Concept, ContentReport.concept_id == Concept.id, isouter=True)
        .join(User, ContentReport.reported_user_id == User.id, isouter=True)
        .where(*w)
    )
    stmt = (
        stmt_base.order_by(
            desc(ContentReport.priority).nulls_last(),
            ContentReport.created_at.asc(),
        )
        .offset(skip)
        .limit(limit)
    )
    rows = session.exec(stmt).all()
    out: List[Tuple[ContentReport, str]] = []
    for report, concept_term, reported_username in rows:
        if concept_term:
            term = concept_term
        elif report.report_target_type == "user":
            term = f"@{reported_username}" if reported_username else "(deleted user)"
        else:
            term = "(deleted card)"
        out.append((report, term))
    return out, total


def get_content_reports_over_time(
    session: Session,
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    statuses: Optional[List[str]],
    reason_codes: Optional[List[str]],
    priority_min: Optional[int],
    priority_max: Optional[int],
    report_target_types: Optional[List[str]],
) -> List[Tuple[str, int]]:
    """
    Daily counts of reports created in [from, to] (inclusive calendar days).

    Returns list of (date_str YYYY-MM-DD, count).
    """
    w = _content_report_where(
        from_s=from_s,
        to_s=to_s,
        statuses=statuses,
        reason_codes=reason_codes,
        priority_min=priority_min,
        priority_max=priority_max,
        report_target_types=report_target_types,
    )
    day_bucket = func.date_trunc("day", ContentReport.created_at).label("day")
    stmt = (
        select(day_bucket, func.count(ContentReport.id))
        .where(*w)
        .group_by(day_bucket)
        .order_by(day_bucket)
    )
    rows = session.exec(stmt).all()
    out: List[Tuple[str, int]] = []
    for day_val, cnt in rows:
        if day_val is None:
            continue
        if isinstance(day_val, datetime):
            date_str = day_val.strftime("%Y-%m-%d")
        else:
            date_str = str(day_val)[:10]
        out.append((date_str, int(cnt)))
    return out


def list_distinct_reason_codes(session: Session) -> List[str]:
    """Distinct reason_code values in DB, merged with allowed client codes."""
    stmt = select(ContentReport.reason_code).distinct()
    rows = session.exec(stmt).all()
    seen = set(ALLOWED_REASON_CODES)
    for row in rows:
        code = row[0] if isinstance(row, tuple) else row
        if code is not None:
            seen.add(str(code))
    return sorted(seen)


def list_distinct_report_target_types(session: Session) -> List[str]:
    stmt = select(ContentReport.report_target_type).distinct()
    rows = session.exec(stmt).all()
    seen = {"card", "user"}
    for row in rows:
        code = row[0] if isinstance(row, tuple) else row
        if code is not None:
            seen.add(str(code))
    return sorted(seen)


def patch_content_report(
    session: Session,
    report_id: int,
    *,
    status: Optional[str],
    priority: Optional[int],
) -> Optional[ContentReport]:
    """Update report status and/or priority. Returns None if not found."""
    row = session.get(ContentReport, report_id)
    if row is None:
        return None
    if status is not None:
        if status not in ALLOWED_REPORT_STATUSES:
            raise ValueError(f"invalid status: {status}")
        row.status = status
    if priority is not None:
        row.priority = priority
    if status is None and priority is None:
        raise ValueError("at least one of status or priority required")
    session.add(row)
    session.commit()
    session.refresh(row)
    return row
