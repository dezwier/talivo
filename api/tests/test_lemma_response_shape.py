"""
Snapshot regression tests for the lemma HTTP response shape.

Locks down the top-level keys returned by `GET /api/v1/lemmas/concept/{id}`
so that the planned thinning of `endpoints/lemma.py` (Phase 7) cannot silently
change the wire format consumed by the Flutter app.

These are key-set assertions, not value snapshots: values are spot-checked
where they exercise concrete branches (entry_kind word vs. sentence,
script_text rows, lemma_word fields).
"""
from __future__ import annotations

from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    Concept,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    LemmaWord,
    Script,
)


def _ensure_latin_default_for(session: Session, language_code: str) -> int:
    latin = session.exec(select(Script).where(Script.code == "latin")).first()
    if latin is None:
        latin = Script(code="latin", name="Latin", type="alphabet")
        session.add(latin)
        session.commit()
        session.refresh(latin)
    if session.get(LanguageScript, (language_code, latin.id)) is None:
        session.add(
            LanguageScript(
                language_code=language_code,
                script_id=latin.id,
                is_default=True,
                learning_order=1,
            )
        )
        session.commit()
    return latin.id


# Top-level keys every entry in the lemma list response must always include.
# Changing this set is a wire-format break and requires a coordinated client
# change (see refactor-boundaries.md).
_LEMMA_REQUIRED_KEYS = {
    "id",
    "concept_id",
    "language_code",
    "description",
    "ipa",
    "entry_kind",
    "lemma_word",
    "script_texts",
}

_SCRIPT_TEXT_REQUIRED_KEYS = {"script_code", "text"}

_LEMMA_WORD_REQUIRED_KEYS = {"pos", "gender", "article", "example_sentence"}


def test_lemma_response_shape_word_entry(client, test_user):
    """Word-entry lemma exposes all top-level keys plus a populated lemma_word."""
    user, _ = test_user
    with Session(engine) as session:
        if session.get(Language, "nl") is None:
            session.add(Language(code="nl", name="Dutch"))
            session.commit()
        latin_id = _ensure_latin_default_for(session, "nl")

        concept = Concept(user_id=user.id, term="huis")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="nl",
            entry_kind="word",
            description="A dwelling.",
            ipa="ɦœys",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=latin_id, text="huis"))
        session.add(
            LemmaWord(
                lemma_id=lemma.id,
                pos="noun",
                gender="neuter",
                article="het",
                example_sentence="Het huis is groot.",
            )
        )
        session.commit()
        concept_id = concept.id

    response = client.get(f"/api/v1/lemmas/concept/{concept_id}")
    assert response.status_code == 200
    payload = response.json()
    assert isinstance(payload, list) and len(payload) == 1

    row = payload[0]
    missing = _LEMMA_REQUIRED_KEYS - row.keys()
    assert not missing, f"missing top-level lemma keys: {missing}"

    # script_texts shape
    assert isinstance(row["script_texts"], list) and row["script_texts"]
    for st in row["script_texts"]:
        st_missing = _SCRIPT_TEXT_REQUIRED_KEYS - st.keys()
        assert not st_missing, f"missing script_text keys: {st_missing}"

    # lemma_word shape (must be present and populated for word entry_kind)
    assert row["entry_kind"] == "word"
    word = row["lemma_word"]
    assert word is not None
    word_missing = _LEMMA_WORD_REQUIRED_KEYS - word.keys()
    assert not word_missing, f"missing lemma_word keys: {word_missing}"
    assert word["gender"] == "neuter"
    assert word["article"] == "het"


def test_lemma_response_shape_sentence_entry_keeps_keys(client, test_user):
    """Sentence-entry lemmas keep the same top-level shape; lemma_word may be null."""
    user, _ = test_user
    with Session(engine) as session:
        if session.get(Language, "nl") is None:
            session.add(Language(code="nl", name="Dutch"))
            session.commit()
        latin_id = _ensure_latin_default_for(session, "nl")

        concept = Concept(user_id=user.id, term="Hello world")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="nl",
            entry_kind="sentence",
            description="A greeting clause.",
            ipa=None,
            status="active",
            source="test",
        )
        session.add(lemma)
        session.flush()
        session.add(
            LemmaScript(lemma_id=lemma.id, script_id=latin_id, text="Hallo wereld.")
        )
        session.commit()
        concept_id = concept.id

    response = client.get(f"/api/v1/lemmas/concept/{concept_id}")
    assert response.status_code == 200
    payload = response.json()
    assert isinstance(payload, list) and len(payload) == 1

    row = payload[0]
    missing = _LEMMA_REQUIRED_KEYS - row.keys()
    assert not missing, f"missing top-level lemma keys: {missing}"
    assert row["entry_kind"] == "sentence"
    # lemma_word is allowed to be None for non-word entries.
    assert row["lemma_word"] is None
