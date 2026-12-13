"""Cascade delete for lemmas (endpoint helper)."""

from sqlmodel import Session, select

from app.core.exceptions import AuthorizationError, NotFoundError
from app.models.models import (
    Exercise,
    GrammarCatalogLemma,
    Lemma,
    LemmaScript,
    LemmaWord,
    UserLemmaScript,
)
from app.services.concept_service import user_can_edit_concept
from app.services.grammar_breakdown_service.service import delete_all_breakdowns_for_lemma
from app.services.lemma_service.versions import delete_versions


def delete_lemma_for_editor(
    session: Session,
    *,
    lemma_id: int,
    editor_user_id: int,
) -> None:
    """
    Delete a lemma and associated user-lemma-script / exercise links; grammar breakdown rows.
    Raises NotFoundError on missing lemma, AuthorizationError on forbidden editor.
    """
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise NotFoundError("Lemma not found")
    if not user_can_edit_concept(session, lemma.concept_id, editor_user_id):
        raise AuthorizationError("Concept does not belong to you")

    user_lemma_scripts = session.exec(
        select(UserLemmaScript).where(UserLemmaScript.lemma_id == lemma_id)
    ).all()

    user_lemma_script_ids = [row.id for row in user_lemma_scripts if row.id is not None]
    if user_lemma_script_ids:
        exercises = session.exec(
            select(Exercise).where(Exercise.user_lemma_script_id.in_(user_lemma_script_ids))  # type: ignore[arg-type]
        ).all()
        for exercise in exercises:
            exercise.user_lemma_script_id = None
            session.add(exercise)

    for user_lemma_script in user_lemma_scripts:
        session.delete(user_lemma_script)

    delete_all_breakdowns_for_lemma(session, lemma_id)
    delete_versions(session, [lemma_id])
    # Rows keyed by the lemma go first: their lemma_id is part of the key and cannot be blanked.
    for model in (GrammarCatalogLemma, LemmaScript, LemmaWord):
        for row in session.exec(select(model).where(model.lemma_id == lemma_id)).all():
            session.delete(row)
    session.flush()
    session.expire(lemma)  # forget the loaded texts, or deleting the lemma touches them again

    session.delete(lemma)
    session.commit()
