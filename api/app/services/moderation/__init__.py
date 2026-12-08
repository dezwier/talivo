"""Talivo's reports on the shared lfd-moderation (learnfromdata/shared/moderation/SPEC.md).

Targets: "card" (a concept; owner is its last editor) and "user".
Screenshots go to the media store under assets/report-screenshots/, like before.
"""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from lfd_media import MediaConfig, MediaStore
from lfd_moderation import NotFound, ReportError, Reports, Screenshots, Target, user_target
from sqlmodel import Session, select

from app.models.models import Concept, ContentReport, Lemma, User
from app.services import object_storage
from app.utils.assets_utils import get_assets_directory

# Released app builds send these names; see user_router(aliases=).
LEGACY_FIELDS = {
    "report_target_type": "target_type",
    "concept_id": "target_id",
    "reported_user_id": "target_id",
}


def _store() -> MediaStore:
    if object_storage.object_storage_enabled():
        return object_storage.media_store()
    # Local runs: keys are relative to the folder that holds assets/.
    return MediaStore(MediaConfig(local_dir=str(get_assets_directory().parent)))


class _MediaStore:
    """Resolves the store per call, so settings changed in tests or at runtime apply."""

    def put(self, key: str, data: bytes, content_type: Optional[str] = None) -> str:
        return _store().put(key, data, content_type=content_type)

    def get(self, key: str) -> Optional[bytes]:
        return _store().get(key)

    def delete(self, key: str) -> bool:
        return _store().delete(key)


def owner_of_card(
    concept: Concept, lemma_src: Optional[Lemma], lemma_tgt: Optional[Lemma]
) -> int:
    """The last editor among the concept and the reported sides."""
    candidates = [(concept.updated_at, concept.updated_by_user_id)]
    for lemma in (lemma_src, lemma_tgt):
        if lemma is not None:
            candidates.append((lemma.updated_at, lemma.updated_by_user_id))
    _, editor = max(candidates, key=lambda c: c[0] or datetime.min)
    return editor or concept.user_id


def _card_owner(session: Session, concept_id: int, fields: dict) -> int:
    concept = session.get(Concept, concept_id)
    if concept is None:
        raise NotFound("concept not found")
    sides = []
    for name in ("lemma_source_id", "lemma_target_id"):
        lemma_id = fields.get(name)
        lemma = session.get(Lemma, lemma_id) if lemma_id is not None else None
        if lemma_id is not None and (lemma is None or lemma.concept_id != concept_id):
            raise ReportError(f"{name} not found or does not belong to this concept")
        sides.append(lemma)
    return owner_of_card(concept, *sides)


def _card_terms(session: Session, ids: list) -> dict:
    return dict(session.exec(select(Concept.id, Concept.term).where(Concept.id.in_(ids))).all())


reports = Reports(
    ContentReport,
    [
        Target("card", _card_owner, _card_terms, extra=("lemma_source_id", "lemma_target_id")),
        user_target(User),
    ],
    screenshots=Screenshots(_MediaStore(), prefix="assets/report-screenshots/"),
)
