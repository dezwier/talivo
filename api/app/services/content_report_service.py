"""
Create content reports and resolve attributed owner (last editor heuristic).
"""
import logging
import uuid
from datetime import datetime, timezone
from typing import Optional, Tuple

from sqlalchemy import desc
from sqlmodel import Session, select

from app.models.models import Concept, Lemma, ContentReport, User
from app.services.image_service import process_report_screenshot_image
from app.utils.assets_utils import ensure_assets_directory

logger = logging.getLogger(__name__)

ALLOWED_REASON_CODES = frozenset(
    {
        "spam",
        "harassment_or_abuse",
        "incorrect_or_misleading",
        "copyright_or_ip",
        "duplicate_or_low_quality",
        "other",
    }
)

# Matches admin queue: new/in_review block a second report from the same user for the same concept.
PENDING_REPORT_STATUSES = frozenset({"new", "in_review"})

ERR_PENDING_REPORT_EXISTS = (
    "A report for this content is already being reviewed."
)


def resolve_owned_by_user_id(
    concept: Concept,
    lemma_src: Optional[Lemma],
    lemma_tgt: Optional[Lemma],
) -> Optional[int]:
    """Pick the user to attribute ownership using latest updated_at among concept and lemmas.

    The result can be null after the creator account is deleted; shared concepts
    and lemmas are retained with user audit FKs cleared.
    """
    z = datetime.min
    # Naive comparison: DB stores naive UTC for most timestamps
    def ts(dt: Optional[datetime]) -> datetime:
        return dt if dt is not None else z

    best_label: str
    best_time = z
    best_label = "c"
    best_time = ts(concept.updated_at)

    st = ts(lemma_src.updated_at) if lemma_src is not None else z
    if st > best_time:
        best_time = st
        best_label = "s"
    tt = ts(lemma_tgt.updated_at) if lemma_tgt is not None else z
    if tt > best_time:
        best_time = tt
        best_label = "t"

    if best_label == "c":
        return concept.updated_by_user_id or concept.user_id
    if best_label == "s" and lemma_src is not None:
        return lemma_src.updated_by_user_id or concept.user_id
    if best_label == "t" and lemma_tgt is not None:
        return lemma_tgt.updated_by_user_id or concept.user_id
    return concept.user_id


def validate_lemmas_for_concept(
    session: Session,
    concept_id: Optional[int],
    lemma_source_id: Optional[int],
    lemma_target_id: Optional[int],
) -> Tuple[Optional[Lemma], Optional[Lemma]]:
    """Return lemma rows if IDs are provided and belong to concept; raise ValueError on mismatch."""
    src: Optional[Lemma] = None
    tgt: Optional[Lemma] = None
    if lemma_source_id is not None:
        src = session.get(Lemma, lemma_source_id)
        if src is None or src.concept_id != concept_id:
            raise ValueError("source lemma not found or does not belong to this concept")
    if lemma_target_id is not None:
        tgt = session.get(Lemma, lemma_target_id)
        if tgt is None or tgt.concept_id != concept_id:
            raise ValueError("target lemma not found or does not belong to this concept")
    return src, tgt


def save_content_report_screenshot(file_content: bytes) -> str:
    """Preserve aspect ratio and lossless PNG encoding; write under assets/report-screenshots/."""
    image_bytes = process_report_screenshot_image(file_content)
    assets_root = ensure_assets_directory(["report-screenshots"])
    # ensure_assets_directory returns the assets root; subdirs are created but path must include them
    # (same pattern as audio_service / image_service users/).
    out_dir = assets_root / "report-screenshots"
    filename = f"{uuid.uuid4().hex}.png"
    path = out_dir / filename
    path.write_bytes(image_bytes)
    return f"/assets/report-screenshots/{filename}"


def get_latest_content_report_for_user_concept(
    session: Session,
    *,
    reported_by_user_id: int,
    concept_id: int,
) -> Optional[ContentReport]:
    """Latest report by this user for this concept, or None."""
    stmt = (
        select(ContentReport)
        .where(
            ContentReport.reported_by_user_id == reported_by_user_id,
            ContentReport.concept_id == concept_id,
        )
        .order_by(desc(ContentReport.created_at))
        .limit(1)
    )
    return session.exec(stmt).first()


def get_latest_user_report_for_user_target(
    session: Session,
    *,
    reported_by_user_id: int,
    reported_user_id: int,
) -> Optional[ContentReport]:
    stmt = (
        select(ContentReport)
        .where(
            ContentReport.reported_by_user_id == reported_by_user_id,
            ContentReport.report_target_type == "user",
            ContentReport.reported_user_id == reported_user_id,
        )
        .order_by(desc(ContentReport.created_at))
        .limit(1)
    )
    return session.exec(stmt).first()


def create_content_report(
    session: Session,
    *,
    concept_id: int,
    lemma_source_id: Optional[int],
    lemma_target_id: Optional[int],
    reported_by_user_id: int,
    reason_code: str,
    reason_text: Optional[str],
    screenshot_bytes: Optional[bytes],
    report_target_type: str = "card",
    reported_user_id: Optional[int] = None,
) -> ContentReport:
    if reason_code not in ALLOWED_REASON_CODES:
        raise ValueError("invalid reason_code")

    if report_target_type not in {"card", "user"}:
        raise ValueError("invalid report_target_type")

    concept: Optional[Concept] = None
    if report_target_type == "card":
        if concept_id is None:
            raise ValueError("concept_id is required for card reports")
        concept = session.get(Concept, concept_id)
        if concept is None:
            raise ValueError("concept not found")
    else:
        if reported_user_id is None:
            raise ValueError("reported_user_id is required for user reports")
        target_user = session.get(User, reported_user_id)
        if target_user is None:
            raise ValueError("reported user not found")
        if reported_user_id == reported_by_user_id:
            raise ValueError("cannot report yourself")

    if report_target_type == "card":
        latest = get_latest_content_report_for_user_concept(
            session,
            reported_by_user_id=reported_by_user_id,
            concept_id=concept_id,
        )
    else:
        latest = get_latest_user_report_for_user_target(
            session,
            reported_by_user_id=reported_by_user_id,
            reported_user_id=reported_user_id or 0,
        )
    if latest is not None and latest.status in PENDING_REPORT_STATUSES:
        raise ValueError(ERR_PENDING_REPORT_EXISTS)

    lemma_src: Optional[Lemma] = None
    lemma_tgt: Optional[Lemma] = None
    owned_by: Optional[int] = None
    if report_target_type == "card":
        lemma_src, lemma_tgt = validate_lemmas_for_concept(
            session, concept_id, lemma_source_id, lemma_target_id
        )
        assert concept is not None
        owned_by = resolve_owned_by_user_id(concept, lemma_src, lemma_tgt)
    else:
        owned_by = reported_user_id

    image_url: Optional[str] = None
    if screenshot_bytes:
        image_url = save_content_report_screenshot(screenshot_bytes)

    now = datetime.now(timezone.utc).replace(tzinfo=None)
    row = ContentReport(
        concept_id=concept_id,
        lemma_source_id=lemma_source_id if report_target_type == "card" else None,
        lemma_target_id=lemma_target_id if report_target_type == "card" else None,
        report_target_type=report_target_type,
        reported_user_id=reported_user_id if report_target_type == "user" else None,
        reported_by_user_id=reported_by_user_id,
        owned_by_user_id=owned_by,
        reason_text=(reason_text.strip() if reason_text else None) or None,
        reason_code=reason_code,
        status="new",
        priority=None,
        created_at=now,
        image_url=image_url,
    )
    session.add(row)
    session.commit()
    session.refresh(row)
    logger.info(
        "content_report id=%s concept=%s by=%s",
        row.id,
        concept_id,
        reported_by_user_id,
    )
    return row


def cancel_report_if_new(
    session: Session,
    *,
    report_id: int,
    reported_by_user_id: int,
) -> bool:
    """Cancel (delete) a report only when owned by user and status is new."""
    row = session.get(ContentReport, report_id)
    if row is None or row.reported_by_user_id != reported_by_user_id:
        return False
    if row.status != "new":
        raise ValueError("Only reports with status 'new' can be cancelled")
    session.delete(row)
    session.commit()
    return True
