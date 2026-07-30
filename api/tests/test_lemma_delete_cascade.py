"""DELETE /lemmas/{id} must cascade LemmaScript / LemmaWord before Lemma."""

import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.models.models import (
    Concept,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    LemmaWord,
    Script,
)
from conftest import engine


def test_delete_lemma_with_script_and_word_succeeds(
    client: TestClient,
    test_user: tuple,
):
    """Generated lemmas have LemmaScript rows; delete must not 500."""
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]

    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()

        script_id = 910000 + (int(suffix[:6], 16) % 99999)
        while session.get(Script, script_id) is not None:
            script_id += 1
        session.add(Script(id=script_id, code=f"latin_{suffix}", name="Latin", type="alphabet"))
        session.flush()

        if session.get(LanguageScript, ("en", script_id)) is None:
            session.add(
                LanguageScript(
                    language_code="en",
                    script_id=script_id,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.flush()

        concept = Concept(user_id=user.id, term=f"del_lemma_{suffix}")
        session.add(concept)
        session.flush()

        lemma = Lemma(concept_id=concept.id, language_code="en")
        session.add(lemma)
        session.flush()

        session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text="hello"))
        session.add(LemmaWord(lemma_id=lemma.id, pos="noun"))
        session.commit()

        lemma_id = lemma.id

    response = client.delete(f"/api/v1/lemmas/{lemma_id}", headers=headers)
    assert response.status_code == 204, response.text

    with Session(engine) as session:
        assert session.get(Lemma, lemma_id) is None
        assert (
            session.exec(select(LemmaScript).where(LemmaScript.lemma_id == lemma_id)).first()
            is None
        )
        assert (
            session.exec(select(LemmaWord).where(LemmaWord.lemma_id == lemma_id)).first()
            is None
        )
