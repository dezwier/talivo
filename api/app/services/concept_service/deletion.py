"""
Concept deletion cascades.

Three public entry points wrap a single internal helper that owns the cascade
order required by the schema (LemmaScript/LemmaWord rows with composite PKs
must be deleted before their Lemma row to avoid SQLAlchemy nulling FK
columns). The variants differ only in:

- whether they ``commit`` at the end, and
- whether they remove user-progress rows (UserLemmaScript + linked Exercises)
  for *all* users, or skip them entirely.

The "owned resources only" variant is meant for the user-deletion flow, which
must not touch other users' progress.
"""
from __future__ import annotations

import logging

from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.models import (
    Concept,
    Exercise,
    GrammarBreakdown,
    GrammarCatalogLemma,
    Lemma,
    LemmaScript,
    LemmaWord,
    UserLemmaScript,
)
from app.models.user_notification import UserNotification
from app.services.image_service.service import concept_image_asset_path, get_concept_image_path
from app.services.object_storage import delete_object, object_storage_enabled

logger = logging.getLogger(__name__)

def _delete_concept_cascade(
    session: Session,
    concept_id: int,
    *,
    commit: bool,
    include_user_progress: bool,
) -> None:
    """Delete a concept and its dependent rows in the correct order.

    Args:
        session: DB session.
        concept_id: Concept to delete.
        commit: Commit at the end (else caller commits).
        include_user_progress: Also delete UserLemmaScript rows for all users
            and null out exercise references. Set False for the
            user-deletion flow ("owned resources only").
    """
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")

    # Best-effort image cleanup; ignore filesystem/R2 errors so DB cleanup proceeds.
    if object_storage_enabled():
        # The WebP and a JPEG from before the WebP backfill, if it is still there.
        delete_object(concept_image_asset_path(concept_id))
        delete_object(f"/assets/{concept_id}.jpg")
    else:
        image_path = get_concept_image_path(concept_id)
        if image_path.exists():
            try:
                image_path.unlink()
            except OSError:
                pass

    for concept_topic in session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
    ).all():
        session.delete(concept_topic)

    for n in session.exec(
        select(UserNotification).where(UserNotification.concept_id == concept_id)
    ).all():
        session.delete(n)

    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == concept_id)
    ).all()
    lemma_ids = [lemma.id for lemma in lemmas]

    if object_storage_enabled():
        for lemma_id in lemma_ids:
            if lemma_id is not None:
                delete_object(f"/assets/audio/{lemma_id}.mp3")

    if lemma_ids:
        for grammar_tag in session.exec(
            select(GrammarCatalogLemma).where(GrammarCatalogLemma.lemma_id.in_(lemma_ids))  # type: ignore[attr-defined]
        ).all():
            session.delete(grammar_tag)

        for grammar_breakdown in session.exec(
            select(GrammarBreakdown).where(GrammarBreakdown.lemma_id.in_(lemma_ids))  # type: ignore[attr-defined]
        ).all():
            session.delete(grammar_breakdown)

        if include_user_progress:
            user_lemma_scripts = session.exec(
                select(UserLemmaScript).where(UserLemmaScript.lemma_id.in_(lemma_ids))  # type: ignore[attr-defined]
            ).all()
            user_lemma_script_ids = [
                row.id for row in user_lemma_scripts if row.id is not None
            ]
            if user_lemma_script_ids:
                for exercise in session.exec(
                    select(Exercise).where(
                        Exercise.user_lemma_script_id.in_(user_lemma_script_ids)  # type: ignore[arg-type]
                    )
                ).all():
                    exercise.user_lemma_script_id = None
                    session.add(exercise)
            for user_lemma_script in user_lemma_scripts:
                session.delete(user_lemma_script)

        # LemmaScript / LemmaWord use lemma_id in composite PK; delete rows
        # before Lemma, or SQLAlchemy tries to null FK columns when deleting
        # Lemma (AssertionError).
        for ls in session.exec(
            select(LemmaScript).where(LemmaScript.lemma_id.in_(lemma_ids))  # type: ignore[attr-defined]
        ).all():
            session.delete(ls)
        for lw in session.exec(
            select(LemmaWord).where(LemmaWord.lemma_id.in_(lemma_ids))  # type: ignore[attr-defined]
        ).all():
            session.delete(lw)

    for lemma in lemmas:
        session.delete(lemma)

    session.delete(concept)

    if commit:
        session.commit()
        logger.info(f"Deleted concept {concept_id} and all associated resources")
    elif include_user_progress:
        logger.info(
            f"Deleted concept {concept_id} and all associated resources (no commit)"
        )
    else:
        logger.info(
            f"Deleted concept {concept_id} owned resources only (no user progress deletion)"
        )


def delete_concept_and_associated_resources(session: Session, concept_id: int) -> None:
    """Delete a concept, its lemmas, and *all* user progress for them. Commits."""
    _delete_concept_cascade(
        session, concept_id, commit=True, include_user_progress=True
    )


def delete_concept_and_associated_resources_no_commit(
    session: Session, concept_id: int
) -> None:
    """Same as :func:`delete_concept_and_associated_resources` but caller commits."""
    _delete_concept_cascade(
        session,
        concept_id,
        commit=False,
        include_user_progress=True,
    )


def delete_concept_owned_resources_only(session: Session, concept_id: int) -> None:
    """Delete a concept's owned rows without touching any user-progress rows.

    Use during account deletion, only for concepts where no other user has
    progress for the lemmas. Caller is responsible for committing.
    """
    _delete_concept_cascade(
        session, concept_id, commit=False, include_user_progress=False
    )
