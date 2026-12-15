"""Which lemma a prefill item adds the current text model's version to, instead of making a new
lemma: ``lemma_needing_version`` (nightly) and ``rerun_version_target`` (a rerun).

A pair is to make when it has no lemma, or an AI-made one without a version of the current text
model (``current_model("text")``): a new model counts as missing everywhere, so there is no
separate rerun. A lemma a person typed (no version at all) is never redone. The work list itself
is the Cards tab's (``admin_cards.candidates``)."""

from __future__ import annotations

from sqlalchemy import and_, exists, func, select
from sqlmodel import Session

from app.models.concept_topic import ConceptTopic
from app.models.lemma import Lemma
from app.models.lemma_version import LemmaVersion
from app.services.ai_model_service import current_model


def lacks_current_version(model: str):
    """SQL: the lemma is AI-made (has a version) but none of ``model``."""
    return and_(
        exists().where(LemmaVersion.lemma_id == Lemma.id),
        ~exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model),
    )


def lemma_needing_version(session: Session, concept_id: int, language_code: str) -> int | None:
    """The id of this pair's lemma when it only lacks the current model's version (that version is
    added next to it: ids, user progress and audio stay); None when there is no such lemma."""
    row = session.exec(
        select(Lemma.id).where(
            Lemma.concept_id == concept_id,
            func.lower(Lemma.language_code) == language_code.strip().lower(),
            lacks_current_version(current_model("text")),
        )
    ).first()
    return int(row[0]) if row is not None else None


def rerun_version_target(session: Session, concept_id: int, language_code: str) -> int | None:
    """For a rerun (the admin's Cards tab): the lemma whose current-model version alone is made
    again, or None to make the lemma itself (missing, or made by the current model on a topic
    card, where it is updated in place: id, progress and audio stay).

    A lemma made by an older model keeps its rows and gets the current model's version; so does a
    card without a topic, whose lemma would otherwise be replaced by a new one."""
    model = current_model("text")
    row = session.exec(
        select(Lemma.id).where(
            Lemma.concept_id == concept_id,
            func.lower(Lemma.language_code) == language_code.strip().lower(),
            exists().where(LemmaVersion.lemma_id == Lemma.id),
        )
    ).first()
    if row is None:
        return None
    lemma_id = int(row[0])
    older = session.exec(
        select(LemmaVersion.model).where(LemmaVersion.lemma_id == lemma_id, LemmaVersion.model != model)
    ).first()
    on_topic = session.exec(select(ConceptTopic.concept_id).where(ConceptTopic.concept_id == concept_id)).first()
    return lemma_id if older is not None or on_topic is None else None
