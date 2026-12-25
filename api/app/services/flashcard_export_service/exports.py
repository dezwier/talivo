"""Flashcard exports as background jobs: the API side (ask, list, download, delete).

POST asks for an export: a ``flashcard_export`` row plus a job on the shared lfd-jobs queue,
in one transaction. The worker prints the PDF (``worker.run_flashcard_export``), stores it in
the media bucket and sends a push. The user's past exports stay listed; their files are
deleted after ``RETENTION_DAYS`` and can then be made again. See docs/flashcard-export.md.
"""
from __future__ import annotations

import uuid
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional

from sqlalchemy import delete
from sqlmodel import Session, col, select

from app.core.jobs import USER_QUEUE, jobs
from app.models.concept import Concept
from app.models.flashcard_export import FlashcardExport
from app.models.flashcard_export_log import FlashcardExportLog
from app.models.topic import Topic
from app.models.user import User
from app.models.user_notification import UserNotification
from app.services.concept_service import (
    get_weekly_export_count,
    get_weekly_export_limit,
    readable_concepts,
    user_this_week_utc_range,
)
from app.services.concept_service.pack_order import pack_keys
from app.services.flashcard_export_service import files
from app.services.pack_access import PREMIUM_REQUIRED, drop_locked
from app.services.subscription_service import is_user_subscriber

JOB_KIND = "flashcard_export"
MAX_CARDS = 1500
RETENTION_DAYS = 7
# Exports waiting or printing at once per user; more is refused until one is done.
MAX_ACTIVE_PER_USER = 3
HISTORY_LIMIT = 50
# Below a learner's card setup (10), above background top-ups (0).
_PRIORITY = 5
# One retry: a worker restart or a flaky photo fetch should not cost the user the export.
_MAX_ATTEMPTS = 2


class ExportRefused(Exception):
    """The export cannot be made: ``status_code`` and ``detail`` for the HTTP answer."""

    def __init__(self, status_code: int, detail: str) -> None:
        super().__init__(detail)
        self.status_code = status_code
        self.detail = detail


def _now() -> datetime:
    return datetime.utcnow()


def _iso(value: Optional[datetime]) -> Optional[str]:
    return value.isoformat() + "Z" if value else None


def _unlimited(session: Session, user: User) -> bool:
    return bool(getattr(user, "is_admin", False)) or is_user_subscriber(session, user.id)


def _take_quota(session: Session, user: User) -> Optional[int]:
    """Free users: one weekly export used now (the log row's id), or ExportRefused."""
    if _unlimited(session, user):
        return None
    limit = get_weekly_export_limit(False)
    if limit is not None and get_weekly_export_count(session, user.id, timezone_str=user.timezone) >= limit:
        _, end_naive = user_this_week_utc_range(user.timezone)
        raise ExportRefused(
            403, f"Weekly export limit reached ({limit} per week). Resets at {end_naive.isoformat()}Z."
        )
    log = FlashcardExportLog(user_id=user.id, created_at=_now())
    session.add(log)
    session.flush()
    return log.id


def give_back_quota(session: Session, export: FlashcardExport) -> None:
    """A failed export does not count against the weekly limit. Caller commits."""
    if export.quota_log_id is None:
        return
    log = session.get(FlashcardExportLog, export.quota_log_id)
    if log is not None:
        session.delete(log)
    export.quota_log_id = None


def _active_count(session: Session, user_id: int) -> int:
    rows = session.exec(
        select(FlashcardExport.job_id)
        .where(FlashcardExport.user_id == user_id)
        .where(col(FlashcardExport.file_key).is_(None))
        .where(col(FlashcardExport.error).is_(None))
        .where(col(FlashcardExport.job_id).is_not(None))
    ).all()
    found = jobs.get_many([j for j in rows if j])
    return sum(1 for job in found.values() if job.active)


def create_export(
    session: Session,
    user: User,
    *,
    concept_ids: List[int],
    languages_front: List[str],
    languages_back: List[str],
    arrange_for_a4: bool = False,
    include_title_card: bool = False,
    learning_script_codes: Optional[List[str]] = None,
    topic_id: Optional[int] = None,
    landscape: bool = False,
) -> FlashcardExport:
    """Record the export and queue its job (one transaction). Raises ExportRefused."""
    ids = list(dict.fromkeys(int(i) for i in concept_ids))
    if not ids:
        raise ExportRefused(400, "concept_ids cannot be empty")
    if len(ids) > MAX_CARDS:
        raise ExportRefused(400, f"At most {MAX_CARDS} cards per export")
    if not languages_front or not languages_back:
        raise ExportRefused(400, "languages_front and languages_back cannot be empty")
    if _active_count(session, user.id) >= MAX_ACTIVE_PER_USER:
        raise ExportRefused(429, "Exports are still being prepared; wait until one is ready")
    # Only cards the user may see.
    readable = set(
        session.exec(select(Concept.id).where(col(Concept.id).in_(ids), readable_concepts(user))).all()
    )
    ids = [i for i in ids if i in readable]
    if not ids:
        raise ExportRefused(404, "No valid concepts found")
    # Premium packs print for premium only; a free user's export leaves their cards out.
    ids = drop_locked(session, user, ids)
    if not ids:
        raise ExportRefused(403, PREMIUM_REQUIRED)
    # A pack's words print by their number in the pack, whatever order the app asked in. Cards
    # with no place in a pack (sentences, user decks) follow: by their date (the photo's), old
    # to new, then the undated in the order asked (sorted is stable).
    keys = pack_keys(session, ids, languages_front[0])  # the order of the language learned
    dates = dict(
        session.exec(
            select(Concept.id, Concept.photo_created_at).where(
                col(Concept.id).in_(ids), col(Concept.photo_created_at).isnot(None)
            )
        ).all()
    )
    ids = sorted(
        ids,
        key=lambda i: (
            i not in keys,
            keys.get(i, 0),
            i not in dates,
            dates[i].replace(tzinfo=None) if i in dates else datetime.min,
        ),
    )

    quota_log_id = _take_quota(session, user)
    export = FlashcardExport(
        id=str(uuid.uuid4()),
        user_id=user.id,
        created_at=_now(),
        concept_ids=ids,
        options={
            "language_front": languages_front[0],
            "language_back": languages_back[0],
            "arrange_for_a4": bool(arrange_for_a4),
            "landscape": bool(landscape),
            "include_title_card": bool(include_title_card),
            "learning_script_codes": list(learning_script_codes or []) or None,
            "topic_id": int(topic_id) if topic_id is not None else None,
        },
        card_count=len(ids),
        quota_log_id=quota_log_id,
    )
    session.add(export)
    session.flush()
    export.job_id = jobs.enqueue(
        JOB_KIND,
        {"export_id": export.id},
        queue=USER_QUEUE,
        subject=f"flashcard_export:{export.id}",
        owner=str(user.id),
        priority=_PRIORITY,
        max_attempts=_MAX_ATTEMPTS,
        progress={"stage": "queued", "cards_done": 0, "cards_total": len(ids)},
        conn=session,
    )
    session.commit()
    session.refresh(export)
    return export


def export_again(session: Session, user: User, export_id: str) -> FlashcardExport:
    """A new export with the same cards and options (an expired or failed one, say)."""
    old = get_export(session, user, export_id)
    o = old.options or {}
    return create_export(
        session,
        user,
        concept_ids=list(old.concept_ids or []),
        languages_front=[o.get("language_front") or ""],
        languages_back=[o.get("language_back") or ""],
        arrange_for_a4=bool(o.get("arrange_for_a4")),
        include_title_card=bool(o.get("include_title_card")),
        learning_script_codes=o.get("learning_script_codes"),
        topic_id=o.get("topic_id"),
        landscape=bool(o.get("landscape")),
    )


def get_export(session: Session, user: User, export_id: str) -> FlashcardExport:
    export = session.get(FlashcardExport, export_id)
    if export is None or export.user_id != user.id:
        raise ExportRefused(404, "Export not found")
    return export


def list_exports(session: Session, user: User) -> List[FlashcardExport]:
    return list(
        session.exec(
            select(FlashcardExport)
            .where(FlashcardExport.user_id == user.id)
            .order_by(col(FlashcardExport.created_at).desc())
            .limit(HISTORY_LIMIT)
        ).all()
    )


def filename_for(export: FlashcardExport) -> str:
    o = export.options or {}
    layout = ("a4" if o.get("arrange_for_a4") else "a7") + ("-landscape" if o.get("landscape") else "")
    langs = "-".join(x for x in (o.get("language_front"), o.get("language_back")) if x)
    day = (export.created_at or _now()).strftime("%Y-%m-%d")
    return f"talivo-flashcards-{langs}-{layout}-{day}.pdf".replace("--", "-")


def _topic_names(session: Optional[Session], exports: List[FlashcardExport]) -> Dict[int, str]:
    """The name of the topic each export was made from, by topic id (one query)."""
    ids = {int(t) for e in exports if (t := (e.options or {}).get("topic_id")) is not None}
    if session is None or not ids:
        return {}
    rows = session.exec(select(Topic.id, Topic.name).where(col(Topic.id).in_(ids))).all()
    return {i: name.strip() for i, name in rows if (name or "").strip()}


def describe(
    exports: List[FlashcardExport], session: Optional[Session] = None
) -> List[Dict[str, Any]]:
    """The API's view of each export; running ones read their job's progress (one query).

    With ``session``, each says the topic it was made from (its name now; none once the
    topic is deleted)."""
    topics = _topic_names(session, exports)
    pending = [e.job_id for e in exports if e.job_id and not e.file_key and not e.error]
    found = jobs.get_many(pending) if pending else {}
    out = []
    for e in exports:
        progress = None
        if e.file_deleted_at:
            status = "expired"
        elif e.file_key:
            status = "ready"
        elif e.error:
            status = "failed"
        else:
            job = found.get(e.job_id or "")
            if job is not None and job.status == "pending":
                status = "queued"
                progress = job.progress
            elif job is not None and job.status == "running":
                status = "running"
                progress = job.progress
            else:
                # Finished without a file (worker lost, cancelled) or purged: the sweep records it.
                status = "failed"
        o = e.options or {}
        out.append({
            "id": e.id,
            "status": status,
            "created_at": _iso(e.created_at),
            "finished_at": _iso(e.finished_at),
            "expires_at": _iso(e.expires_at),
            "card_count": e.card_count,
            "printed_count": e.printed_count,
            "page_count": e.page_count,
            "file_size": e.file_size,
            "filename": filename_for(e),
            "language_front": o.get("language_front"),
            "language_back": o.get("language_back"),
            "topic": topics.get(int(o["topic_id"])) if o.get("topic_id") is not None else None,
            "arrange_for_a4": bool(o.get("arrange_for_a4")),
            "landscape": bool(o.get("landscape")),
            "include_title_card": bool(o.get("include_title_card")),
            "progress": progress,
            "error": e.error if status == "failed" else None,
        })
    return out


def download_link(export: FlashcardExport) -> Dict[str, Any]:
    """Where to fetch the PDF: a signed bucket URL, or None (GET .../file serves it)."""
    if not export.file_key or export.file_deleted_at:
        raise ExportRefused(410, "This export has expired; make it again")
    return {
        "url": files.signed_url(export.file_key),
        "filename": filename_for(export),
        "file_size": export.file_size,
        "expires_in": files.SIGNED_URL_SECONDS,
    }


def delete_export(session: Session, user: User, export_id: str) -> None:
    """Remove an export from the history: stop its job, delete its file and row."""
    export = get_export(session, user, export_id)
    if export.job_id and not export.file_key and not export.error:
        job = jobs.get(export.job_id)
        if job is not None and job.active:
            jobs.cancel(export.job_id)
            give_back_quota(session, export)
    if export.file_key and not export.file_deleted_at:
        files.delete_pdf(export.file_key)
    delete_notifications(session, [export.id])
    session.delete(export)
    session.commit()


def delete_notifications(session: Session, export_ids: List[str]) -> None:
    """The inbox rows that point to these exports (caller commits)."""
    if export_ids:
        session.exec(delete(UserNotification).where(col(UserNotification.flashcard_export_id).in_(export_ids)))


def delete_exports_for_user(session: Session, user_id: int) -> None:
    """Account deletion: every export's file and row, and their inbox rows (caller commits)."""
    exports = session.exec(select(FlashcardExport).where(FlashcardExport.user_id == user_id)).all()
    delete_notifications(session, [e.id for e in exports])
    for export in exports:
        if export.job_id and not export.file_key:
            job = jobs.get(export.job_id)
            if job is not None and job.active:
                jobs.cancel(export.job_id)
        if export.file_key and not export.file_deleted_at:
            files.delete_pdf(export.file_key)
        session.delete(export)


def retention() -> timedelta:
    return timedelta(days=RETENTION_DAYS)
