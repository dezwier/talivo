"""Words/sentences card-kind filter on concept queries."""
import uuid

from factories import learn_in, make_concept, make_topic
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import ValidationError
from app.models.models import Concept, Lemma, LemmaScript
from app.schemas.filter import FilterConfig
from app.services.filter_service.parsing import parse_card_kinds
from app.services.filter_service.queries import build_filtered_query, count_filtered_concepts


def _add_lemma(
    session: Session,
    *,
    concept_id: int,
    user_id: int,
    term: str,
    script_id: int,
    entry_kind: str,
    language_code: str = "en",
) -> None:
    lemma = Lemma(
        concept_id=concept_id,
        language_code=language_code,
        description=term,
        status="active",
        source="test",
        entry_kind=entry_kind,
    )
    session.add(lemma)
    session.flush()
    session.add(
        LemmaScript(
            lemma_id=lemma.id,
            script_id=script_id,
            text=term,
            is_default=True,
            user_id=user_id,
        )
    )


def test_parse_card_kinds_none_and_empty():
    assert parse_card_kinds(None) is None
    assert parse_card_kinds("") is None
    assert parse_card_kinds("words") == ["words"]
    assert parse_card_kinds("sentences,words") == ["sentences", "words"]


def test_parse_card_kinds_rejects_invalid():
    try:
        parse_card_kinds("noun")
        raise AssertionError("expected ValidationError")
    except ValidationError as exc:
        assert "Invalid card_kinds" in str(exc)


def test_card_kinds_words_excludes_sentences(test_user):
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    word_term = f"word_{suffix}"
    sentence_term = f"sentence_{suffix}"

    with Session(engine) as session:
        script_id = learn_in(session, user)
        word_concept = Concept(user_id=user.id, term=word_term, kind="words")
        sentence_concept = Concept(user_id=user.id, term=sentence_term)
        session.add(word_concept)
        session.add(sentence_concept)
        session.flush()
        _add_lemma(
            session,
            concept_id=word_concept.id,
            user_id=user.id,
            term=word_term,
            script_id=script_id,
            entry_kind="word",
        )
        _add_lemma(
            session,
            concept_id=sentence_concept.id,
            user_id=user.id,
            term=sentence_term,
            script_id=script_id,
            entry_kind="sentence",
        )
        session.commit()

        words_query = build_filtered_query(
            FilterConfig(
                user_id=user.id,
                visible_languages="en",
                card_kinds="words",
                only_own_concepts=True,
            )
        )
        word_terms = {row.term for row in session.exec(words_query).all()}
        sentences_query = build_filtered_query(
            FilterConfig(
                user_id=user.id,
                visible_languages="en",
                card_kinds="sentences",
                only_own_concepts=True,
            )
        )
        sentence_terms = {row.term for row in session.exec(sentences_query).all()}
        all_query = build_filtered_query(
            FilterConfig(
                user_id=user.id,
                visible_languages="en",
                card_kinds="words,sentences",
                only_own_concepts=True,
            )
        )
        all_terms = {row.term for row in session.exec(all_query).all()}

    assert word_term in word_terms
    assert sentence_term not in word_terms
    assert sentence_term in sentence_terms
    assert word_term not in sentence_terms
    assert {word_term, sentence_term} <= all_terms


def _terms(session: Session, user_id: int, **filters) -> set[str]:
    query = build_filtered_query(
        FilterConfig(user_id=user_id, visible_languages="en", only_own_concepts=True, **filters)
    )
    return {row.term for row in session.exec(query).all()}


def _word_and_sentence(session: Session, user) -> tuple[str, str]:
    """A word card and a sentence card of this user, each with an English lemma and no deck."""
    suffix = uuid.uuid4().hex[:8]
    script_id = learn_in(session, user)
    terms = (f"word_{suffix}", f"sentence_{suffix}")
    for term, kind, entry_kind in zip(terms, ("words", "sentences"), ("word", "sentence")):
        concept = make_concept(session, user_id=user.id, term=term, kind=kind)
        _add_lemma(
            session,
            concept_id=concept.id,
            user_id=user.id,
            term=term,
            script_id=script_id,
            entry_kind=entry_kind,
        )
    session.commit()
    return terms


def test_filter_reads_the_stored_kind_not_the_format(test_user):
    """A sentence card stays one, whatever its part of speech, lemmas or deck say."""
    user, _ = test_user
    term = f"noun_{uuid.uuid4().hex[:8]}"

    with Session(engine) as session:
        script_id = learn_in(session, user)
        deck = make_topic(session, owner=user, name=f"words_{term}", word_type="words")
        concept = make_concept(
            session, user_id=user.id, term=term, kind="sentences", word_type="noun", topic_ids=[deck.id]
        )
        _add_lemma(
            session,
            concept_id=concept.id,
            user_id=user.id,
            term=term,
            script_id=script_id,
            entry_kind="word",
        )
        session.commit()

        assert term in _terms(session, user.id, card_kinds="sentences")
        assert term not in _terms(session, user.id, card_kinds="words")


def test_no_card_kinds_returns_both(test_user):
    user, _ = test_user

    with Session(engine) as session:
        word, sentence = _word_and_sentence(session, user)

        assert {word, sentence} <= _terms(session, user.id)


def test_both_kinds_returns_both(test_user):
    user, _ = test_user

    with Session(engine) as session:
        word, sentence = _word_and_sentence(session, user)

        assert {word, sentence} <= _terms(session, user.id, card_kinds="words,sentences")


def test_facet_counts_and_count_total_respect_kind(client: TestClient, test_user):
    user, headers = test_user

    with Session(engine) as session:
        _word_and_sentence(session, user)
        make_concept(session, user_id=user.id, term=f"extra_{uuid.uuid4().hex[:8]}", kind="sentences")

    def without_topic(**filters):
        response = client.post(
            "/api/v1/dictionary/facet-counts",
            headers=headers,
            json={
                "filter_config": {
                    "user_id": user.id,
                    "visible_languages": "en",
                    "only_own_concepts": True,
                    **filters,
                }
            },
        )
        assert response.status_code == 200
        return response.json()["total_concepts_without_topic"]

    def total(query: str = "") -> int:
        response = client.get(f"/api/v1/concepts/count/total{query}", headers=headers)
        assert response.status_code == 200
        return response.json()["count"]

    assert without_topic(card_kinds="words") == 1
    assert without_topic(card_kinds="sentences") == 1
    assert without_topic() == 2
    assert total("?kind=words") == 1
    assert total("?kind=sentences") == 2
    assert total() == 3


def test_count_total_rejects_an_unknown_kind(client: TestClient, test_user):
    _, headers = test_user

    response = client.get("/api/v1/concepts/count/total?kind=noun", headers=headers)

    assert response.status_code == 422


def test_dictionary_include_total_count_is_real_count(client: TestClient, test_user):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    sentence_terms = [f"sent_{suffix}_{i}" for i in range(3)]

    with Session(engine) as session:
        script_id = learn_in(session, user)
        for term in sentence_terms:
            concept = Concept(user_id=user.id, term=term)
            session.add(concept)
            session.flush()
            _add_lemma(
                session,
                concept_id=concept.id,
                user_id=user.id,
                term=term,
                script_id=script_id,
                entry_kind="sentence",
            )
        session.commit()

        filter_config = FilterConfig(
            user_id=user.id,
            visible_languages="en",
            card_kinds="sentences",
            only_own_concepts=True,
        )
        real_count = count_filtered_concepts(session, filter_config)

    body = {
        "filter_config": {
            "user_id": user.id,
            "visible_languages": "en",
            "card_kinds": "sentences",
            "only_own_concepts": True,
        },
        "page": 1,
        "page_size": 1,
        "sort_by": "alphabetical",
    }
    watermark = client.post("/api/v1/dictionary", json=body, headers=headers)
    assert watermark.status_code == 200
    assert watermark.json()["total"] <= 2

    counted = client.post(
        "/api/v1/dictionary",
        json={**body, "include_total_count": True},
        headers=headers,
    )
    assert counted.status_code == 200
    assert counted.json()["total"] == real_count
    assert real_count >= 3
