"""Flashcard exports: the worker side (print, store, notify) and the hourly sweep.

The job payload holds only the export id; the request lives on the ``flashcard_export`` row.
Progress goes on the job (``cards_done`` / ``cards_total``, ``stage``), which also renews the
job's lease between parts. Cancel (the user deleted the export) is checked after each part.
"""
from __future__ import annotations

import asyncio
import logging
import math
from datetime import datetime, timedelta, timezone
from typing import Any, Dict

from lfd_jobs.queue import Cancelled, Job, JobFailed, LeaseLost
from sqlmodel import Session, col, select

from app.core.database import engine
from app.core.jobs import jobs
from app.models.flashcard_export import FlashcardExport
from app.services.flashcard_export_service import files
from app.services.flashcard_export_service.exports import delete_notifications, give_back_quota, retention
from app.services.flashcard_service.card_meta import topic_name
from app.services.flashcard_service.html_export import build_sides, load_concepts, render_pdf_in_parts

logger = logging.getLogger(__name__)

# Rows of exports whose file was deleted stay in the history this long.
_HISTORY_DAYS = 180
# A file no row points to is deleted once it is this old (younger ones may be mid-save).
_ORPHAN_AFTER = timedelta(hours=1)
# How often the "preparing" stage writes progress (concepts).
_PREPARE_STEP = 50


def _page_count(cards: int, title: bool, arrange_for_a4: bool) -> int:
    fronts = cards + (3 if title else 0)  # the title card, the guide and the closing card
    if arrange_for_a4:
        return 2 * math.ceil(fronts / 8)
    return 2 * fronts


def _notify(session: Session, export: FlashcardExport, ready: bool) -> None:
    from app.services.notification_service.push import send_flashcard_export_push

    try:
        send_flashcard_export_push(session, export, ready=ready)
    except Exception:  # noqa: BLE001 - the export is done either way
        logger.warning("Export push failed export_id=%s", export.id, exc_info=True)


def _record_failure(session: Session, export: FlashcardExport, message: str) -> None:
    export.error = (message or "Export failed")[:500]
    export.finished_at = datetime.utcnow()
    give_back_quota(session, export)
    session.add(export)
    session.commit()
    _notify(session, export, ready=False)


def run_flashcard_export(job: Job) -> Dict[str, Any]:
    export_id = job.payload["export_id"]
    with Session(engine) as session:
        export = session.get(FlashcardExport, export_id)
        if export is None:
            # Deleted by the user before or while it ran.
            raise Cancelled()
        try:
            return _print(session, job, export)
        except (Cancelled, LeaseLost):
            raise
        except JobFailed as e:
            _record_failure(session, export, str(e))
            raise
        except Exception as e:
            if job.attempts < job.max_attempts:
                logger.warning("Export %s attempt %s failed; retrying", export_id, job.attempts, exc_info=True)
                raise
            logger.exception("Export %s failed", export_id)
            session.rollback()
            _record_failure(session, export, "The export could not be printed")
            raise JobFailed(str(e) or e.__class__.__name__) from e


def _print(session: Session, job: Job, export: FlashcardExport) -> Dict[str, Any]:
    o = export.options or {}
    total = export.card_count

    def prepared(done: int) -> None:
        if done % _PREPARE_STEP == 0:
            jobs.progress(job, {"stage": "preparing", "cards_done": done, "cards_total": total})

    jobs.progress(job, {"stage": "preparing", "cards_done": 0, "cards_total": total})
    concepts = load_concepts(session, export.concept_ids or [])
    topic = topic_name(session, o.get("topic_id"))
    sides = build_sides(
        session,
        concepts,
        o.get("language_front") or "",
        o.get("language_back") or "",
        learning_script_codes=o.get("learning_script_codes"),
        with_images=False,
        on_concept=prepared,
        topic=topic,
    )
    if not sides:
        raise JobFailed("None of these cards has both languages", code="NO_CARDS")
    cards = len(sides) // 2
    arrange_for_a4 = bool(o.get("arrange_for_a4"))
    title = bool(o.get("include_title_card")) and cards >= 6

    def printed(done: int, of: int) -> None:
        if jobs.cancel_requested(job):
            raise Cancelled()
        jobs.progress(job, {"stage": "printing", "cards_done": done, "cards_total": of})

    jobs.progress(job, {"stage": "printing", "cards_done": 0, "cards_total": cards})
    pdf = asyncio.run(
        render_pdf_in_parts(
            session,
            sides,
            arrange_for_a4=arrange_for_a4,
            include_title_card=title,
            topic=topic if title else None,
            on_part=printed,
            landscape=bool(o.get("landscape")),
        )
    )
    jobs.progress(job, {"stage": "saving", "cards_done": cards, "cards_total": cards})
    key = files.export_key(export.user_id, export.id)
    files.put_pdf(key, pdf)

    now = datetime.utcnow()
    export.file_key = key
    export.file_size = len(pdf)
    export.page_count = _page_count(cards, title, arrange_for_a4)
    export.printed_count = cards
    export.finished_at = now
    export.expires_at = now + retention()
    session.add(export)
    session.commit()
    logger.info("Export %s ready: %s cards, %s bytes", export.id, cards, len(pdf))
    _notify(session, export, ready=True)
    return {"export_id": export.id, "cards": cards, "file_size": len(pdf)}


def sweep_flashcard_exports() -> int:
    """Hourly (worker): delete expired files, record exports whose job died, drop old history."""
    now = datetime.utcnow()
    changed = 0
    with Session(engine) as session:
        for export in session.exec(
            select(FlashcardExport)
            .where(col(FlashcardExport.file_key).is_not(None))
            .where(col(FlashcardExport.file_deleted_at).is_(None))
            .where(col(FlashcardExport.expires_at) < now)
        ).all():
            if files.delete_pdf(export.file_key or ""):
                export.file_deleted_at = now
                session.add(export)
                changed += 1

        unfinished = session.exec(
            select(FlashcardExport)
            .where(col(FlashcardExport.file_key).is_(None))
            .where(col(FlashcardExport.error).is_(None))
            .where(col(FlashcardExport.created_at) < now - timedelta(minutes=10))
        ).all()
        found = jobs.get_many([e.job_id for e in unfinished if e.job_id])
        for export in unfinished:
            job = found.get(export.job_id or "")
            if job is None or not job.active:
                export.error = "The export stopped before it finished"
                export.finished_at = now
                give_back_quota(session, export)
                session.add(export)
                changed += 1

        old = session.exec(
            select(FlashcardExport).where(col(FlashcardExport.created_at) < now - timedelta(days=_HISTORY_DAYS))
        ).all()
        delete_notifications(session, [e.id for e in old])
        for export in old:
            if export.file_key and not export.file_deleted_at:
                files.delete_pdf(export.file_key)
            session.delete(export)
            changed += 1
        session.commit()

        changed += _delete_orphan_files(session)
    return changed


def _delete_orphan_files(session: Session) -> int:
    """Files no live row points to: a delete that failed after its row went (a deleted
    export or account), or a save that finished after its export was deleted."""
    live = set(
        session.exec(
            select(FlashcardExport.file_key)
            .where(col(FlashcardExport.file_key).is_not(None))
            .where(col(FlashcardExport.file_deleted_at).is_(None))
        ).all()
    )
    cutoff = datetime.now(timezone.utc) - _ORPHAN_AFTER
    deleted = 0
    for key, modified in files.list_pdfs():
        if key in live or (modified is not None and modified > cutoff):
            continue
        if files.delete_pdf(key):
            logger.info("Deleted export file with no export: %s", key)
            deleted += 1
    return deleted
