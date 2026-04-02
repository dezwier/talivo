"""Admin operations on content_report (list, stats, update)."""
from typing import List, Optional, Tuple

from sqlalchemy import desc, func, select
from sqlmodel import Session

from app.models.content_report import ContentReport
from app.models.models import Concept

ALLOWED_REPORT_STATUSES = frozenset({"new", "in_review", "resolved", "dismissed"})


def list_content_reports_admin(
    session: Session,
    *,
    status_filter: Optional[str],
    skip: int,
    limit: int,
) -> Tuple[List[Tuple[ContentReport, str]], int]:
    """
    Paginated list with concept term; sort: priority DESC NULLS LAST, created_at ASC.
    """
    count_stmt = select(func.count(ContentReport.id))
    stmt_base = select(ContentReport, Concept.term).join(
        Concept, ContentReport.concept_id == Concept.id
    )
    if status_filter is not None:
        count_stmt = count_stmt.where(ContentReport.status == status_filter)
        stmt_base = stmt_base.where(ContentReport.status == status_filter)

    # scalar() returns int; .one() can return a 1-column Row and breaks response validation
    raw_total = session.scalar(count_stmt)
    total = int(raw_total) if raw_total is not None else 0

    stmt = (
        stmt_base.order_by(
            desc(ContentReport.priority).nulls_last(),
            ContentReport.created_at.asc(),
        )
        .offset(skip)
        .limit(limit)
    )
    rows = session.exec(stmt).all()
    return [tuple(r) for r in rows], total


def content_report_stats(session: Session) -> List[Tuple[str, int]]:
    """Count reports grouped by status."""
    stmt = (
        select(ContentReport.status, func.count(ContentReport.id))
        .group_by(ContentReport.status)
        .order_by(ContentReport.status)
    )
    return [(str(s), int(c)) for s, c in session.exec(stmt).all()]


def patch_content_report(
    session: Session,
    report_id: int,
    *,
    status: Optional[str],
    priority: Optional[int],
) -> Optional[ContentReport]:
    """Update status and/or priority. Returns None if not found."""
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
