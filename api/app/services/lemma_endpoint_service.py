"""Endpoint-facing orchestration helpers for lemma routes."""
from typing import Optional

from sqlmodel import Session, select

from app.models.models import Lemma
from app.services.lemma_response_service import build_lemma_response
from app.services.lemma_script_service import build_lemma_script_payloads


def list_lemmas(
    session: Session,
    *,
    skip: int,
    limit: int,
    concept_id: Optional[int],
    language_code: Optional[str],
):
    """Return paginated LemmaResponse payloads with script payloads attached."""
    query = select(Lemma)

    if concept_id is not None:
        query = query.where(Lemma.concept_id == concept_id)

    if language_code is not None:
        query = query.where(Lemma.language_code == language_code.lower())

    lemmas = session.exec(
        query.offset(skip).limit(limit).order_by(Lemma.created_at.desc())
    ).all()
    script_payloads = build_lemma_script_payloads(
        session, [lemma.id for lemma in lemmas if lemma.id is not None]
    )
    return [
        build_lemma_response(lemma, script_payloads.get(lemma.id, []))
        for lemma in lemmas
    ]
