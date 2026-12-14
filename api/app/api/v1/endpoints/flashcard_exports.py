"""
Flashcard exports as background jobs (see docs/flashcard-export.md).

POST queues an export and answers at once; the worker prints the PDF and sends a push when
it is ready. The app lists the user's exports (Settings, Exports), polls one while it runs,
and downloads a ready one through a short-lived link. Free users: 1 export per week.
"""
from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.flashcard import (
    FlashcardExportDownloadOut,
    FlashcardExportListOut,
    FlashcardExportOut,
    FlashcardExportRequest,
)
from app.services.flashcard_export_service import exports, files

router = APIRouter(prefix="/flashcard-exports", tags=["flashcard-export"])


def _refused(e: exports.ExportRefused) -> HTTPException:
    return HTTPException(status_code=e.status_code, detail=e.detail)


def _one(export, session: Session) -> FlashcardExportOut:
    return FlashcardExportOut(**exports.describe([export], session)[0])


@router.post("", response_model=FlashcardExportOut, status_code=status.HTTP_202_ACCEPTED)
def create_flashcard_export(
    request: FlashcardExportRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Queue an export of up to 1500 cards; returns it with status queued."""
    try:
        export = exports.create_export(
            session,
            current_user,
            concept_ids=request.concept_ids,
            languages_front=request.languages_front,
            languages_back=request.languages_back,
            arrange_for_a4=request.arrange_for_a4,
            include_title_card=request.include_title_card,
            learning_script_codes=request.learning_script_codes,
            topic_id=request.topic_id,
            landscape=request.landscape,
        )
    except exports.ExportRefused as e:
        raise _refused(e) from e
    return _one(export, session)


@router.get("", response_model=FlashcardExportListOut)
def list_flashcard_exports(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """The user's exports, newest first (at most 50)."""
    items = exports.describe(exports.list_exports(session, current_user), session)
    return FlashcardExportListOut(
        items=[FlashcardExportOut(**i) for i in items],
        max_cards=exports.MAX_CARDS,
        retention_days=exports.RETENTION_DAYS,
    )


@router.get("/{export_id}", response_model=FlashcardExportOut)
def get_flashcard_export(
    export_id: str,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    try:
        return _one(exports.get_export(session, current_user, export_id), session)
    except exports.ExportRefused as e:
        raise _refused(e) from e


@router.get("/{export_id}/download", response_model=FlashcardExportDownloadOut)
def download_flashcard_export(
    export_id: str,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """A signed link to the PDF (no auth header needed on it), or url null: use /file."""
    try:
        return FlashcardExportDownloadOut(
            **exports.download_link(exports.get_export(session, current_user, export_id))
        )
    except exports.ExportRefused as e:
        raise _refused(e) from e


@router.get("/{export_id}/file")
def flashcard_export_file(
    export_id: str,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """The PDF's bytes, for servers without a media bucket (local runs)."""
    try:
        export = exports.get_export(session, current_user, export_id)
        link = exports.download_link(export)
    except exports.ExportRefused as e:
        raise _refused(e) from e
    data = files.read_pdf(export.file_key or "")
    if data is None:
        raise HTTPException(status_code=status.HTTP_410_GONE, detail="This export has expired; make it again")
    return Response(
        content=data,
        media_type=files.PDF_CONTENT_TYPE,
        headers={"Content-Disposition": f'attachment; filename="{link["filename"]}"'},
    )


@router.post("/{export_id}/again", response_model=FlashcardExportOut, status_code=status.HTTP_202_ACCEPTED)
def export_flashcards_again(
    export_id: str,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """A new export with the same cards and options (counts as an export)."""
    try:
        return _one(exports.export_again(session, current_user, export_id), session)
    except exports.ExportRefused as e:
        raise _refused(e) from e


@router.delete("/{export_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_flashcard_export(
    export_id: str,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Remove from the history: stops it if it is still running, deletes the file."""
    try:
        exports.delete_export(session, current_user, export_id)
    except exports.ExportRefused as e:
        raise _refused(e) from e
    return Response(status_code=status.HTTP_204_NO_CONTENT)
