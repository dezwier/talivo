"""Cascade delete for lemmas (endpoint helper)."""

from fastapi import HTTPException, status
from sqlmodel import Session, select

from app.models.models import (
    Exercise,
    GrammarCatalogLemma,
    Lemma,
    LemmaScript,
    LemmaWord,
    UserLemmaScript,
)
from app.services.concept_service import user_can_edit_concept
from app.services.grammar_breakdown_service import delete_all_breakdowns_for_lemma


def delete_lemma_for_editor(
    session: Session,
    *,
    lemma_id: int,
    editor_user_id: int,
) -> None:
    """
    Delete a lemma and associated user-lemma-script / exercise links; grammar breakdown rows.
    Raises HTTPException on missing lemma or forbidden editor.

    LemmaScript / LemmaWord / GrammarCatalogLemma use lemma_id in a composite PK;
    those rows must be deleted before Lemma or SQLAlchemy raises AssertionError
    while trying to null FK columns that are part of the PK.
    """
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Lemma not found",
        )
    if not user_can_edit_concept(session, lemma.concept_id, editor_user_id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )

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

    for grammar_tag in session.exec(
        select(GrammarCatalogLemma).where(GrammarCatalogLemma.lemma_id == lemma_id)
    ).all():
        session.delete(grammar_tag)

    for lemma_script in session.exec(
        select(LemmaScript).where(LemmaScript.lemma_id == lemma_id)
    ).all():
        session.delete(lemma_script)

    for lemma_word in session.exec(
        select(LemmaWord).where(LemmaWord.lemma_id == lemma_id)
    ).all():
        session.delete(lemma_word)

    session.delete(lemma)
    session.commit()
