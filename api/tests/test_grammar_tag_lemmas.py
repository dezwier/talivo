"""grammar_tag_lemmas selects sentence lemmas only (not words/phrases)."""
from __future__ import annotations

from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_tag_lemmas as tag_job
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Language, Lemma
from app.services.grammar_catalog_service.pair import GrammarPair


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _lemma(
    session: Session,
    *,
    user_id: int,
    term: str,
    entry_kind: str,
    word_type: str | None = None,
) -> Lemma:
    concept = Concept(user_id=user_id, term=term, word_type=word_type)
    session.add(concept)
    session.flush()
    lemma = Lemma(
        concept_id=concept.id,
        language_code="it",
        entry_kind=entry_kind,
    )
    session.add(lemma)
    session.flush()
    return lemma


def test_fetch_lemmas_skips_words_and_phrases(test_user):
    user, _headers = test_user
    pair = GrammarPair(native="en", learning="it")
    with Session(engine) as session:
        _ensure_lang(session, "it", "Italian")
        word = _lemma(session, user_id=user.id, term="ciao", entry_kind="word")
        phrase = _lemma(session, user_id=user.id, term="buona sera", entry_kind="phrase")
        sentence = _lemma(
            session, user_id=user.id, term="Ciao, come stai?", entry_kind="sentence"
        )
        pos_sentence = _lemma(
            session,
            user_id=user.id,
            term="Il gatto dorme.",
            entry_kind="sentence",
            word_type="noun",
        )
        session.commit()
        fetched = tag_job._fetch_lemmas(session, pair, overwrite=True)
        ids = {int(row.id) for row in fetched if row.id is not None}
        word_id = int(word.id)
        phrase_id = int(phrase.id)
        sentence_id = int(sentence.id)
        pos_sentence_id = int(pos_sentence.id)

    assert sentence_id in ids
    assert word_id not in ids
    assert phrase_id not in ids
    assert pos_sentence_id not in ids


def test_delete_non_sentence_tags_keeps_sentence_links(test_user):
    user, _headers = test_user
    pair = GrammarPair(native="en", learning="it")
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        catalog = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="syntax.test",
            description="d",
            example="e",
            cefr="A1",
            step=1,
        )
        session.add(catalog)
        session.flush()
        word = _lemma(session, user_id=user.id, term="ciao", entry_kind="word")
        sentence = _lemma(
            session, user_id=user.id, term="Ciao, come stai?", entry_kind="sentence"
        )
        for lemma in (word, sentence):
            session.add(
                GrammarCatalogLemma(
                    grammar_catalog_id=int(catalog.id),
                    lemma_id=int(lemma.id),
                    confidence_score=0.9,
                    is_primary=True,
                    native_language_code="en",
                    learning_language_code="it",
                )
            )
        session.commit()
        removed = tag_job._delete_non_sentence_tags(session, [pair])
        remaining = session.exec(select(GrammarCatalogLemma)).all()
        remaining_ids = {int(row.lemma_id) for row in remaining}
        word_id = int(word.id)
        sentence_id = int(sentence.id)

    assert removed >= 1
    assert sentence_id in remaining_ids
    assert word_id not in remaining_ids
