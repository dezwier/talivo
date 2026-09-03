"""CEFR progress tracks: thresholds, counters, and endpoints."""
from datetime import datetime

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    AiConversation,
    AiMessage,
    Concept,
    GrammarCatalog,
    GrammarQuestion,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    Script,
    User,
    UserGrammarQuestion,
    UserLemmaScript,
)
from app.services.cefr_progress_service import (
    COMMUNICATION_THRESHOLDS,
    THEORY_THRESHOLDS,
    VOCABULARY_THRESHOLDS,
    credited_communication_words,
    resolve_level,
)


def _ensure_language(session: Session, code: str) -> int:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=code.upper()))
        session.flush()
    latin = session.exec(select(Script).where(Script.code == "latin")).first()
    if latin is None:
        latin = Script(code="latin", name="Latin", type="alphabet")
        session.add(latin)
        session.flush()
    if session.get(LanguageScript, (code, latin.id)) is None:
        session.add(
            LanguageScript(
                language_code=code,
                script_id=latin.id,
                is_default=True,
                learning_order=1,
            )
        )
        session.flush()
    return int(latin.id)


def _add_graduated_term(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    term: str,
    script_id: int,
    leitner_bin: int = 8,
) -> None:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.flush()
    lemma = Lemma(
        concept_id=concept.id,
        language_code=language_code,
        status="active",
        source="test",
    )
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text=term))
    session.add(
        UserLemmaScript(
            user_id=user_id,
            lemma_id=lemma.id,
            script_id=script_id,
            leitner_bin=leitner_bin,
        )
    )
    session.flush()


def _add_quiz_attempts(
    session: Session,
    *,
    user_id: int,
    learning_language_code: str,
    succeeded_count: int,
    failed_count: int = 0,
) -> None:
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code=learning_language_code,
        name=f"g.track.{learning_language_code}",
        description="d",
        example="e",
        cefr="A1",
        step=1,
    )
    session.add(catalog)
    session.flush()
    question = GrammarQuestion(
        grammar_catalog_id=catalog.id,
        slug="q-1",
        type="mcq",
        prompt="p",
    )
    session.add(question)
    session.flush()
    for _ in range(succeeded_count):
        session.add(
            UserGrammarQuestion(
                user_id=user_id,
                grammar_question_id=question.id,
                succeeded=True,
            )
        )
    for _ in range(failed_count):
        session.add(
            UserGrammarQuestion(
                user_id=user_id,
                grammar_question_id=question.id,
                succeeded=False,
            )
        )
    session.flush()


def _add_conversation_messages(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    messages: list[tuple[str, int, int | None]],
) -> None:
    """messages: (role, word_count, correct_word_count)."""
    conversation = AiConversation(
        user_id=user_id,
        language_code=language_code,
        cefr_level="B1",
    )
    session.add(conversation)
    session.flush()
    for seq, (role, word_count, correct_word_count) in enumerate(messages, start=1):
        session.add(
            AiMessage(
                conversation_id=conversation.id,
                role=role,
                text="x " * word_count,
                modality="text",
                seq=seq,
                word_count=word_count,
                correct_word_count=correct_word_count,
                created_at=datetime.utcnow(),
            )
        )
    session.flush()


def test_resolve_level_is_cumulative():
    assert resolve_level(0, VOCABULARY_THRESHOLDS) == (None, "A1", 500)
    assert resolve_level(499, VOCABULARY_THRESHOLDS) == (None, "A1", 500)
    assert resolve_level(500, VOCABULARY_THRESHOLDS) == ("A1", "A2", 1000)
    assert resolve_level(3999, VOCABULARY_THRESHOLDS) == ("B1", "B2", 4000)
    assert resolve_level(16000, VOCABULARY_THRESHOLDS) == ("C2", None, None)
    assert resolve_level(99999, VOCABULARY_THRESHOLDS) == ("C2", None, None)


def test_theory_and_communication_use_a_thousand_per_level():
    assert THEORY_THRESHOLDS == {
        "A1": 1000,
        "A2": 2000,
        "B1": 3000,
        "B2": 4000,
        "C1": 5000,
        "C2": 6000,
    }
    assert COMMUNICATION_THRESHOLDS == THEORY_THRESHOLDS


def test_credited_words_counts_everything_until_assessed():
    assert credited_communication_words(12, None) == 12
    assert credited_communication_words(None, None) == 0
    assert credited_communication_words(12, 5) == 5
    assert credited_communication_words(12, 0) == 0


def test_cefr_progress_requires_auth(client: TestClient):
    assert client.get("/api/v1/cefr-progress").status_code in (401, 403)


def test_cefr_progress_counts_all_three_tracks(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        _add_graduated_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao mondo",
            script_id=script_id,
        )
        # Not graduated: excluded from the vocabulary track.
        _add_graduated_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ancora imparando",
            script_id=script_id,
            leitner_bin=2,
        )
        _add_quiz_attempts(
            session,
            user_id=user.id,
            learning_language_code="it",
            succeeded_count=3,
            failed_count=2,
        )
        _add_conversation_messages(
            session,
            user_id=user.id,
            language_code="it",
            messages=[("user", 7, None), ("assistant", 40, None), ("user", 5, None)],
        )
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["language_code"] == "it"
    assert body["vocabulary"]["value"] == 2  # "ciao" + "mondo"
    assert body["theory"]["value"] == 3  # successes only
    assert body["communication"]["value"] == 12  # user turns only
    assert body["vocabulary"]["level"] is None
    assert body["vocabulary"]["next_level"] == "A1"
    assert body["vocabulary"]["next_threshold"] == 500
    assert body["theory"]["thresholds"]["A1"] == 1000


def test_cefr_progress_isolates_other_languages(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        _ensure_language(session, "it")
        script_id = _ensure_language(session, "de")
        _add_graduated_term(
            session,
            user_id=user.id,
            language_code="de",
            term="guten tag",
            script_id=script_id,
        )
        _add_quiz_attempts(
            session,
            user_id=user.id,
            learning_language_code="de",
            succeeded_count=4,
        )
        _add_conversation_messages(
            session,
            user_id=user.id,
            language_code="de",
            messages=[("user", 9, None)],
        )
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["vocabulary"]["value"] == 0
    assert body["theory"]["value"] == 0
    assert body["communication"]["value"] == 0


def test_cefr_progress_defaults_to_user_learning_language(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        _ensure_language(session, "it")
        stored = session.get(User, user.id)
        stored.lang_learning = "it"
        session.add(stored)
        _add_conversation_messages(
            session,
            user_id=user.id,
            language_code="it",
            messages=[("user", 6, None)],
        )
        session.commit()

    response = client.get("/api/v1/cefr-progress", headers=headers)
    assert response.status_code == 200
    body = response.json()
    assert body["language_code"] == "it"
    assert body["communication"]["value"] == 6


def test_cefr_progress_without_learning_language_returns_zeroed_tracks(
    client: TestClient, auth_headers: dict
):
    response = client.get("/api/v1/cefr-progress", headers=auth_headers)
    assert response.status_code == 200
    body = response.json()
    assert body["language_code"] == ""
    assert body["vocabulary"]["value"] == 0
    assert body["theory"]["next_level"] == "A1"


def test_credited_words_gate_limits_communication_track(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        _ensure_language(session, "it")
        _add_conversation_messages(
            session,
            user_id=user.id,
            language_code="it",
            messages=[("user", 10, 4), ("user", 10, None)],
        )
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    assert response.json()["communication"]["value"] == 14


def test_public_cefr_progress_uses_that_users_learning_language(
    client: TestClient, test_user: tuple
):
    user, _headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        stored = session.get(User, user.id)
        stored.lang_learning = "it"
        session.add(stored)
        _add_graduated_term(
            session,
            user_id=user.id,
            language_code="it",
            term="uno due tre",
            script_id=script_id,
        )
        session.commit()

    response = client.get(f"/api/v1/cefr-progress/public/{user.id}")
    assert response.status_code == 200
    body = response.json()
    assert body["language_code"] == "it"
    assert body["vocabulary"]["value"] == 3


def test_public_cefr_progress_unknown_user_is_404(client: TestClient):
    assert client.get("/api/v1/cefr-progress/public/999999").status_code == 404


def test_sent_message_records_word_count(client: TestClient, test_user: tuple):
    """The persisted user turn carries the word count the track reads."""
    from app.services.conversation_service.service import _persist_user_message

    user, _headers = test_user
    with Session(engine) as session:
        _ensure_language(session, "it")
        conversation = AiConversation(
            user_id=user.id,
            language_code="it",
            cefr_level="B1",
        )
        session.add(conversation)
        session.commit()
        session.refresh(conversation)
        message = _persist_user_message(
            session,
            conversation,
            user_text="Oggi l'acqua è fredda",
            modality="text",
        )
        session.commit()
        assert message.word_count == 5
        assert message.correct_word_count is None
