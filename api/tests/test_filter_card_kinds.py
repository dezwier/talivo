"""Words/sentences card-kind filter on concept queries."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import ValidationError
from app.models.enums import TopicWordType
from app.models.models import (
    Concept,
    ConceptTopic,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    Script,
    Topic,
    User,
)
from app.schemas.filter import FilterConfig
from app.services.filter_service.parsing import parse_card_kinds
from app.services.filter_service.queries import build_filtered_query, count_filtered_concepts


def _ensure_en_script(session: Session, user: User) -> int:
    if session.get(Language, "en") is None:
        session.add(Language(code="en", name="English"))
        session.commit()
    script_id = 1
    if session.get(Script, script_id) is None:
        session.add(Script(id=script_id, code="latin", name="Latin", type="alphabet"))
        session.commit()
    if session.get(LanguageScript, ("en", script_id)) is None:
        session.add(
            LanguageScript(
                language_code="en",
                script_id=script_id,
                is_default=True,
                learning_order=1,
            )
        )
        session.commit()
    user.lang_native = "en"
    user.lang_learning = "en"
    session.add(user)
    session.commit()
    return script_id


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
    phrase_term = f"phrase_{suffix}"

    with Session(engine) as session:
        script_id = _ensure_en_script(session, user)
        word_concept = Concept(user_id=user.id, term=word_term)
        sentence_concept = Concept(user_id=user.id, term=sentence_term)
        phrase_concept = Concept(user_id=user.id, term=phrase_term)
        session.add(word_concept)
        session.add(sentence_concept)
        session.add(phrase_concept)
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
        _add_lemma(
            session,
            concept_id=phrase_concept.id,
            user_id=user.id,
            term=phrase_term,
            script_id=script_id,
            entry_kind="phrase",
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
    assert phrase_term in word_terms
    assert sentence_term not in word_terms
    assert sentence_term in sentence_terms
    assert word_term not in sentence_terms
    assert phrase_term not in sentence_terms
    assert {word_term, sentence_term, phrase_term} <= all_terms


def test_card_kinds_classifies_from_any_lemma_not_visible_language(test_user):
    """Native sentence lemmas must not pull word cards into the sentences filter."""
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    mixed_term = f"mixed_{suffix}"
    sentence_term = f"sentence_{suffix}"

    with Session(engine) as session:
        script_id = _ensure_en_script(session, user)
        if session.get(Language, "nl") is None:
            session.add(Language(code="nl", name="Dutch"))
            session.commit()
        if session.get(LanguageScript, ("nl", script_id)) is None:
            session.add(
                LanguageScript(
                    language_code="nl",
                    script_id=script_id,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

        mixed_concept = Concept(user_id=user.id, term=mixed_term)
        sentence_concept = Concept(user_id=user.id, term=sentence_term)
        session.add(mixed_concept)
        session.add(sentence_concept)
        session.flush()
        _add_lemma(
            session,
            concept_id=mixed_concept.id,
            user_id=user.id,
            term=mixed_term,
            script_id=script_id,
            entry_kind="word",
            language_code="en",
        )
        _add_lemma(
            session,
            concept_id=mixed_concept.id,
            user_id=user.id,
            term=f"{mixed_term}_nl",
            script_id=script_id,
            entry_kind="sentence",
            language_code="nl",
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

        base = dict(
            user_id=user.id,
            visible_languages="en,nl",
            only_own_concepts=True,
        )
        words = {row.term for row in session.exec(
            build_filtered_query(FilterConfig(**base, card_kinds="words"))
        ).all()}
        sentences = {row.term for row in session.exec(
            build_filtered_query(FilterConfig(**base, card_kinds="sentences"))
        ).all()}
        assert mixed_term in words
        assert mixed_term not in sentences
        assert sentence_term in sentences
        assert sentence_term not in words


def test_dictionary_include_total_count_is_real_count(client: TestClient, test_user):
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    sentence_terms = [f"sent_{suffix}_{i}" for i in range(3)]

    with Session(engine) as session:
        script_id = _ensure_en_script(session, user)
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
    watermark = client.post("/api/v1/dictionary", json=body)
    assert watermark.status_code == 200
    assert watermark.json()["total"] <= 2

    counted = client.post(
        "/api/v1/dictionary",
        json={**body, "include_total_count": True},
    )
    assert counted.status_code == 200
    assert counted.json()["total"] == real_count
    assert real_count >= 3


def test_card_kinds_treats_lemma_less_vocab_concepts_as_words(test_user):
    """Vocab A2 cards with no lemmas yet must not appear under sentences."""
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    by_word_type = f"ability_{suffix}"
    by_topic = f"accident_{suffix}"
    sentence_term = f"hello_there_{suffix}"

    with Session(engine) as session:
        _ensure_en_script(session, user)
        topic = Topic(
            name=f"Vocab A2 - Nouns {suffix}",
            word_type=TopicWordType.WORDS,
        )
        session.add(topic)
        session.flush()
        typed = Concept(
            user_id=user.id,
            term=by_word_type,
            word_type="noun",
            cefr="A2",
        )
        topical = Concept(user_id=user.id, term=by_topic, cefr="A2")
        sentence = Concept(user_id=user.id, term=sentence_term)
        session.add(typed)
        session.add(topical)
        session.add(sentence)
        session.flush()
        session.add(ConceptTopic(concept_id=topical.id, topic_id=topic.id))
        session.commit()

        base = dict(
            user_id=user.id,
            visible_languages="en",
            only_own_concepts=True,
        )
        words = {row.term for row in session.exec(
            build_filtered_query(FilterConfig(**base, card_kinds="words"))
        ).all()}
        sentences = {row.term for row in session.exec(
            build_filtered_query(FilterConfig(**base, card_kinds="sentences"))
        ).all()}

    assert by_word_type in words
    assert by_topic in words
    assert sentence_term not in words
    assert by_word_type not in sentences
    assert by_topic not in sentences
    assert sentence_term in sentences
