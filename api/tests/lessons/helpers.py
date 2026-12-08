"""Shared helpers for lessons endpoint tests."""

from datetime import datetime
from typing import Any

from sqlmodel import Session

from app.models.models import (
    Concept,
    Lemma,
    LemmaScript,
    UserLemmaScript,
)


def _create_concept_unit(
    session: Session,
    user_id: int,
    term: str,
    with_user_lemma_script: bool,
    next_review_at: datetime | None = None,
    leitner_bin: int = 1,
    script_id: int = 1,
) -> tuple[int, int]:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.commit()
    session.refresh(concept)

    lemma = Lemma(
        concept_id=concept.id,
        language_code="en",
        description=f"{term} description",
        status="active",
        source="test",
    )
    session.add(lemma)
    session.commit()
    session.refresh(lemma)

    lemma_script = LemmaScript(lemma_id=lemma.id, script_id=script_id, text=term)
    session.add(lemma_script)
    session.commit()

    if with_user_lemma_script:
        session.add(
            UserLemmaScript(
                user_id=user_id,
                lemma_id=lemma.id,
                script_id=script_id,
                leitner_bin=leitner_bin,
                next_review_at=next_review_at,
            )
        )
        session.commit()
    assert concept.id is not None
    assert lemma.id is not None
    return concept.id, lemma.id


def _create_multilang_concept_unit(
    session: Session,
    user_id: int,
    term: str,
    languages: dict[str, dict[str, Any]],
    script_id: int = 1,
) -> int:
    """Create one concept with per-language lemmas; optional UserLemmaScript per language."""
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.commit()
    session.refresh(concept)

    for language_code, opts in languages.items():
        lemma = Lemma(
            concept_id=concept.id,
            language_code=language_code,
            description=f"{term} {language_code}",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)

        lemma_script = LemmaScript(
            lemma_id=lemma.id,
            script_id=script_id,
            text=f"{term}_{language_code}",
        )
        session.add(lemma_script)
        session.commit()

        if opts.get("with_user_lemma_script"):
            session.add(
                UserLemmaScript(
                    user_id=user_id,
                    lemma_id=lemma.id,
                    script_id=script_id,
                    leitner_bin=opts.get("leitner_bin", 1),
                    next_review_at=opts.get("next_review_at"),
                    last_review_time=opts.get("last_review_time"),
                )
            )
            session.commit()

    assert concept.id is not None
    return concept.id


