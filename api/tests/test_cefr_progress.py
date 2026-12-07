"""Skill XP tracks, CEFR milestones, and progress endpoints."""
import uuid
from datetime import datetime

from conftest import _create_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import LemmaEntryKind, TopicVisibility, TopicWordType
from app.models.models import (
    AiConversation,
    AiMessage,
    Concept,
    ConceptTopic,
    GrammarCatalog,
    GrammarQuestion,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    Script,
    Topic,
    User,
    UserGrammarQuestion,
    UserLemmaScript,
    UserTopic,
)
from app.services.cefr_progress_service import credited_communication_words, xp_for_level
from app.services.cefr_progress_service.xp_curve import level_for_xp
from app.services.platform_config import (
    PlatformConfigKey,
    apply_patch,
    reset_cache_for_tests,
)
from app.services.platform_config.progress_defaults import default_cefr_milestones
from app.services.user_grammar_service import record_question_answer, set_article_read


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


def _add_term(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    term: str,
    script_id: int,
    leitner_bin: int = 8,
    entry_kind: LemmaEntryKind = LemmaEntryKind.SENTENCE,
) -> Lemma:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.flush()
    lemma = Lemma(
        concept_id=concept.id,
        language_code=language_code,
        status="active",
        source="test",
        entry_kind=entry_kind,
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
    return lemma


def _unique_word_xp(*, learned: int, reviewed: int = 0, graduated: int = 0) -> int:
    return learned * 20 + reviewed * 5 + graduated * 40


def _review_hops(bin_n: int, *, graduation_bin: int = 8) -> int:
    return max(0, min(bin_n, graduation_bin - 1) - 1)


def _uls_for(session: Session, *, user_id: int, lemma_id: int) -> UserLemmaScript:
    return session.exec(
        select(UserLemmaScript).where(
            UserLemmaScript.user_id == user_id,
            UserLemmaScript.lemma_id == lemma_id,
        )
    ).one()


def _vocabulary_xp(session: Session, *, user_id: int, language_code: str) -> int:
    from app.models.user_skill_xp import SKILL_VOCABULARY, UserSkillXp

    row = session.exec(
        select(UserSkillXp).where(
            UserSkillXp.user_id == user_id,
            UserSkillXp.language_code == language_code,
            UserSkillXp.skill == SKILL_VOCABULARY,
        )
    ).first()
    return int(row.xp) if row is not None else 0


def _add_quiz_attempts(
    session: Session,
    *,
    user_id: int,
    learning_language_code: str,
    succeeded_count: int,
    failed_count: int = 0,
    cefr: str = "A1",
    with_article: bool = False,
) -> GrammarCatalog:
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code=learning_language_code,
        name=f"g.track.{learning_language_code}.{cefr}",
        description="d",
        example="e",
        cefr=cefr,
        step=1,
        title="t" if with_article else None,
        text="article body" if with_article else None,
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
    return catalog


def _add_conversation_messages(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    messages: list[tuple[str, int, int | None]],
    cefr_level: str = "B1",
) -> None:
    conversation = AiConversation(
        user_id=user_id,
        language_code=language_code,
        cefr_level=cefr_level,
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


def test_review_hops_for_bin_caps_before_graduation():
    from app.services.cefr_progress_service.xp_store import review_hops_for_bin

    assert review_hops_for_bin(0, 8) == 0
    assert review_hops_for_bin(1, 8) == 0
    assert review_hops_for_bin(2, 8) == 1
    assert review_hops_for_bin(7, 8) == 6
    assert review_hops_for_bin(8, 8) == 6
    assert review_hops_for_bin(12, 8) == 6


def test_credited_words_counts_everything_until_assessed():
    assert credited_communication_words(12, None) == 12
    assert credited_communication_words(None, None) == 0
    assert credited_communication_words(12, 5) == 5
    assert credited_communication_words(12, 0) == 0


def test_cefr_progress_requires_auth(client: TestClient):
    assert client.get("/api/v1/cefr-progress").status_code in (401, 403)


def test_cefr_progress_backfills_xp_and_reports_levels(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao mondo",
            script_id=script_id,
            leitner_bin=8,
        )
        _add_term(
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

    expected_vocab = _unique_word_xp(
        learned=4,
        reviewed=2 * _review_hops(8) + 2 * _review_hops(2),
        graduated=2,
    )
    expected_talks = 12 * 10

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["language_code"] == "it"
    assert body["vocabulary"]["xp"] == expected_vocab
    assert body["vocabulary"]["level"] == level_for_xp(expected_vocab)
    assert body["theory"]["xp"] == 0  # quizzes on unread articles do not backfill
    assert body["communication"]["xp"] == expected_talks
    assert body["cefr"]["level"] == "A1"
    assert body["cefr"]["next_level"] == "A2"
    assert {m["kind"] for m in body["cefr"]["milestones"]} == {
        "cards",
        "lessons",
        "exercises",
        "talks",
    }
    assert body["vocabulary"]["sources"] == [
        {"kind": "learn_word_card", "count": 4, "xp": 80},
        {
            "kind": "word_bin_advance",
            "count": 2 * _review_hops(8) + 2 * _review_hops(2),
            "xp": 70,
        },
        {"kind": "graduate_word", "count": 2, "xp": 80},
    ]
    assert body["communication"]["sources"] == [
        {"kind": "word_sent", "count": 12, "xp": 120},
    ]
    assert body["theory"]["sources"] == []


def test_word_xp_sources_count_unique_words(client: TestClient, test_user: tuple):
    """Phrase cards and duplicate terms contribute distinct word tokens, not cards."""
    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=2,
            entry_kind=LemmaEntryKind.WORD,
        )
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=2,
            entry_kind=LemmaEntryKind.WORD,
        )
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao mondo",
            script_id=script_id,
            leitner_bin=8,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    sources = {row["kind"]: row for row in body["vocabulary"]["sources"]}
    assert sources["learn_word_card"] == {"kind": "learn_word_card", "count": 2, "xp": 40}
    assert sources["word_bin_advance"] == {
        "kind": "word_bin_advance",
        "count": 2 * _review_hops(8),
        "xp": 60,
    }
    assert sources["graduate_word"] == {"kind": "graduate_word", "count": 2, "xp": 80}
    assert body["vocabulary"]["xp"] == _unique_word_xp(
        learned=2, reviewed=2 * _review_hops(8), graduated=2
    )
    assert "learn_sentence_card" not in sources


def test_cefr_progress_rewrites_stale_stored_xp(client: TestClient, test_user: tuple):
    from app.models.user_skill_xp import (
        SKILL_COMMUNICATION,
        SKILL_THEORY,
        SKILL_VOCABULARY,
        UserSkillXp,
    )

    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=2,
            entry_kind=LemmaEntryKind.WORD,
        )
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=2,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.add(
            UserSkillXp(
                user_id=user.id,
                language_code="it",
                skill=SKILL_VOCABULARY,
                xp=9999,
            )
        )
        session.add(
            UserSkillXp(
                user_id=user.id,
                language_code="it",
                skill=SKILL_THEORY,
                xp=400,
            )
        )
        session.add(
            UserSkillXp(
                user_id=user.id,
                language_code="it",
                skill=SKILL_COMMUNICATION,
                xp=800,
            )
        )
        session.commit()

    expected = _unique_word_xp(learned=1, reviewed=1)
    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["vocabulary"]["xp"] == expected
    assert body["vocabulary"]["sources"] == [
        {"kind": "learn_word_card", "count": 1, "xp": 20},
        {"kind": "word_bin_advance", "count": 1, "xp": 5},
    ]
    assert body["theory"]["xp"] == 0
    assert body["communication"]["xp"] == 0
    with Session(engine) as session:
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == expected


def test_live_vocabulary_xp_awards_each_unique_word_once(test_user: tuple):
    from app.services.cefr_progress_service.awards import award_vocabulary_srs_xp

    user, _headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        first = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=1,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=_uls_for(session, user_id=user.id, lemma_id=first.id),
            language_code="it",
            first_learn=True,
            bin_increased=False,
            graduated=False,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 20

        duplicate = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=1,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=_uls_for(
                session, user_id=user.id, lemma_id=duplicate.id
            ),
            language_code="it",
            first_learn=True,
            bin_increased=False,
            graduated=False,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 20

        phrase = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao mondo",
            script_id=script_id,
            leitner_bin=1,
        )
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=_uls_for(session, user_id=user.id, lemma_id=phrase.id),
            language_code="it",
            first_learn=True,
            bin_increased=False,
            graduated=False,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 40

        phrase_uls = _uls_for(session, user_id=user.id, lemma_id=phrase.id)
        phrase_uls.leitner_bin = 2
        session.add(phrase_uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=phrase_uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=False,
            previous_bin=1,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 50

        first_uls = _uls_for(session, user_id=user.id, lemma_id=first.id)
        first_uls.leitner_bin = 2
        session.add(first_uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=first_uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=False,
            previous_bin=1,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 50

        phrase_uls.leitner_bin = 8
        phrase_uls.graduated_at = datetime.utcnow()
        session.add(phrase_uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=phrase_uls,
            language_code="it",
            first_learn=False,
            bin_increased=False,
            graduated=True,
            previous_bin=2,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 180
        session.commit()


def test_graduate_xp_counts_current_bin_not_graduated_at(
    client: TestClient, test_user: tuple
):
    """A word that left the graduation bin is not a graduated unique word."""
    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        lemma = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=6,
            entry_kind=LemmaEntryKind.WORD,
        )
        uls = _uls_for(session, user_id=user.id, lemma_id=lemma.id)
        uls.graduated_at = datetime.utcnow()
        session.add(uls)
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    sources = {row["kind"]: row for row in body["vocabulary"]["sources"]}
    assert "graduate_word" not in sources
    assert body["vocabulary"]["xp"] == _unique_word_xp(
        learned=1, reviewed=_review_hops(6)
    )


def test_live_graduate_xp_deducts_when_leaving_graduation_bin(test_user: tuple):
    from app.services.cefr_progress_service.awards import award_vocabulary_srs_xp

    user, _headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        lemma = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=8,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.flush()
        uls = _uls_for(session, user_id=user.id, lemma_id=lemma.id)
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=True,
            previous_bin=7,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 40

        uls.leitner_bin = 6
        session.add(uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=uls,
            language_code="it",
            first_learn=False,
            bin_increased=False,
            graduated=False,
            previous_bin=8,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 0
        session.commit()


def test_live_graduate_xp_stays_if_another_card_holds_the_word(test_user: tuple):
    from app.services.cefr_progress_service.awards import award_vocabulary_srs_xp

    user, _headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        first = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=8,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.flush()
        first_uls = _uls_for(session, user_id=user.id, lemma_id=first.id)
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=first_uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=True,
            previous_bin=7,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 40

        duplicate = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=8,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.flush()
        duplicate_uls = _uls_for(session, user_id=user.id, lemma_id=duplicate.id)
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=duplicate_uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=True,
            previous_bin=7,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 40

        duplicate_uls.leitner_bin = 6
        session.add(duplicate_uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=duplicate_uls,
            language_code="it",
            first_learn=False,
            bin_increased=False,
            graduated=False,
            previous_bin=8,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 40
        session.commit()


def test_deleted_cards_are_removed_from_vocabulary_xp(
    client: TestClient, test_user: tuple
):
    from app.services.concept_service import delete_concept_and_associated_resources

    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        lemma = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=8,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.commit()
        concept_id = lemma.concept_id

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    assert response.json()["vocabulary"]["xp"] == _unique_word_xp(
        learned=1, reviewed=_review_hops(8), graduated=1
    )

    with Session(engine) as session:
        delete_concept_and_associated_resources(session, concept_id)

    with Session(engine) as session:
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 0

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    assert response.json()["vocabulary"]["xp"] == 0
    assert response.json()["vocabulary"]["sources"] == []


def test_deleting_duplicate_card_keeps_remaining_unique_word_xp(
    client: TestClient, test_user: tuple
):
    from app.services.concept_service import delete_concept_and_associated_resources

    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        first = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=8,
            entry_kind=LemmaEntryKind.WORD,
        )
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=8,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.commit()
        concept_id = first.concept_id

    with Session(engine) as session:
        delete_concept_and_associated_resources(session, concept_id)

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    assert response.json()["vocabulary"]["xp"] == _unique_word_xp(
        learned=1, reviewed=_review_hops(8), graduated=1
    )


def test_unsubscribed_deck_cards_still_count_in_vocabulary_xp(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        owner = _create_user(
            session, f"deck_owner_{suffix}", f"deck_owner_{suffix}@example.com"
        )
        topic = Topic(
            name=f"Public Deck {suffix}",
            visibility=TopicVisibility.PUBLIC,
            word_type=TopicWordType.WORDS,
        )
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                subscribed=False,
            )
        )
        session.add(
            UserTopic(
                user_id=user.id,
                topic_id=topic.id,
                owner=False,
                subscribed=False,
            )
        )
        concept = Concept(user_id=owner.id, term="ciao")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        lemma = Lemma(
            concept_id=concept.id,
            language_code="it",
            status="active",
            source="test",
            entry_kind=LemmaEntryKind.WORD,
        )
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text="ciao"))
        session.add(
            UserLemmaScript(
                user_id=user.id,
                lemma_id=lemma.id,
                script_id=script_id,
                leitner_bin=8,
            )
        )
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["vocabulary"]["xp"] == _unique_word_xp(
        learned=1, reviewed=_review_hops(8), graduated=1
    )
    sources = {row["kind"]: row for row in body["vocabulary"]["sources"]}
    assert sources["graduate_word"] == {"kind": "graduate_word", "count": 1, "xp": 40}


def test_word_reviews_count_each_bin_until_graduation(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="uno",
            script_id=script_id,
            leitner_bin=1,
            entry_kind=LemmaEntryKind.WORD,
        )
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="due",
            script_id=script_id,
            leitner_bin=3,
            entry_kind=LemmaEntryKind.WORD,
        )
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="sette",
            script_id=script_id,
            leitner_bin=7,
            entry_kind=LemmaEntryKind.WORD,
        )
        _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="dieci",
            script_id=script_id,
            leitner_bin=10,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    sources = {row["kind"]: row for row in body["vocabulary"]["sources"]}
    reviews = _review_hops(1) + _review_hops(3) + _review_hops(7) + _review_hops(10)
    assert sources["learn_word_card"] == {"kind": "learn_word_card", "count": 4, "xp": 80}
    assert sources["word_bin_advance"] == {
        "kind": "word_bin_advance",
        "count": reviews,
        "xp": reviews * 5,
    }
    assert sources["graduate_word"] == {"kind": "graduate_word", "count": 1, "xp": 40}
    assert body["vocabulary"]["xp"] == _unique_word_xp(
        learned=4, reviewed=reviews, graduated=1
    )


def test_live_bin_advance_xp_counts_each_bin_and_deducts(test_user: tuple):
    from app.services.cefr_progress_service.awards import award_vocabulary_srs_xp

    user, _headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        lemma = _add_term(
            session,
            user_id=user.id,
            language_code="it",
            term="ciao",
            script_id=script_id,
            leitner_bin=5,
            entry_kind=LemmaEntryKind.WORD,
        )
        session.flush()
        uls = _uls_for(session, user_id=user.id, lemma_id=lemma.id)
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=False,
            previous_bin=1,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 20

        uls.leitner_bin = 3
        session.add(uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=uls,
            language_code="it",
            first_learn=False,
            bin_increased=False,
            graduated=False,
            previous_bin=5,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 10

        uls.leitner_bin = 8
        session.add(uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=True,
            previous_bin=3,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 70

        uls.leitner_bin = 10
        session.add(uls)
        session.flush()
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=uls,
            language_code="it",
            first_learn=False,
            bin_increased=True,
            graduated=False,
            previous_bin=8,
        )
        assert _vocabulary_xp(session, user_id=user.id, language_code="it") == 70
        session.commit()


def test_cefr_progress_isolates_other_languages(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        _ensure_language(session, "it")
        script_id = _ensure_language(session, "de")
        _add_term(
            session,
            user_id=user.id,
            language_code="de",
            term="guten tag",
            script_id=script_id,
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
    assert body["vocabulary"]["xp"] == 0
    assert body["theory"]["xp"] == 0
    assert body["communication"]["xp"] == 0
    assert body["cefr"]["level"] is None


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
    assert body["communication"]["xp"] == 60
    assert body["cefr"]["level"] == "A1"


def test_cefr_progress_without_learning_language_returns_zeroed_tracks(
    client: TestClient, auth_headers: dict
):
    response = client.get("/api/v1/cefr-progress", headers=auth_headers)
    assert response.status_code == 200
    body = response.json()
    assert body["language_code"] == ""
    assert body["vocabulary"]["xp"] == 0
    assert body["vocabulary"]["level"] == 1
    assert body["vocabulary"]["xp_to_next"] == xp_for_level(2)
    assert body["cefr"]["level"] is None
    assert body["cefr"]["next_level"] == "A1"


def test_public_cefr_progress_uses_that_users_learning_language(
    client: TestClient, test_user: tuple
):
    user, _headers = test_user
    with Session(engine) as session:
        script_id = _ensure_language(session, "it")
        stored = session.get(User, user.id)
        stored.lang_learning = "it"
        session.add(stored)
        _add_term(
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
    assert body["vocabulary"]["xp"] == _unique_word_xp(
        learned=3, reviewed=3 * _review_hops(8), graduated=3
    )
    assert body["cefr"]["level"] == "A1"


def test_public_cefr_progress_unknown_user_is_404(client: TestClient):
    assert client.get("/api/v1/cefr-progress/public/999999").status_code == 404


def test_sent_message_awards_talks_xp(client: TestClient, test_user: tuple):
    from app.models.user_skill_xp import SKILL_COMMUNICATION, UserSkillXp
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
        row = session.exec(
            select(UserSkillXp).where(
                UserSkillXp.user_id == user.id,
                UserSkillXp.language_code == "it",
                UserSkillXp.skill == SKILL_COMMUNICATION,
            )
        ).first()
        assert row is not None
        assert row.xp == 50


def test_article_read_and_later_quiz_award_theory_xp(
    client: TestClient, test_user: tuple
):
    from app.models.user_skill_xp import SKILL_THEORY, UserSkillXp

    user, _headers = test_user
    with Session(engine) as session:
        _ensure_language(session, "it")
        catalog = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="g.lesson.it",
            description="d",
            example="e",
            cefr="A1",
            title="t",
            text="body",
        )
        session.add(catalog)
        session.flush()
        question = GrammarQuestion(
            grammar_catalog_id=catalog.id,
            slug="q-lesson",
            type="mcq",
            prompt="p",
        )
        session.add(question)
        session.commit()
        cid = catalog.id
        qid = question.id

        record_question_answer(
            session, user_id=user.id, grammar_question_id=qid, succeeded=True
        )
        theory = session.exec(
            select(UserSkillXp).where(
                UserSkillXp.user_id == user.id,
                UserSkillXp.skill == SKILL_THEORY,
            )
        ).first()
        assert theory is None or theory.xp == 0

        set_article_read(session, user_id=user.id, grammar_catalog_id=cid, is_read=True)
        theory = session.exec(
            select(UserSkillXp).where(
                UserSkillXp.user_id == user.id,
                UserSkillXp.language_code == "it",
                UserSkillXp.skill == SKILL_THEORY,
            )
        ).first()
        assert theory is not None
        assert theory.xp == 50

        record_question_answer(
            session, user_id=user.id, grammar_question_id=qid, succeeded=True
        )
        session.refresh(theory)
        assert theory.xp == 60


def test_overall_cefr_promotes_when_band_milestones_pass(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    reset_cache_for_tests()
    easy = default_cefr_milestones()
    for band in easy:
        easy[band]["complete_all_words"] = False
        easy[band]["complete_all_lessons"] = False
        easy[band]["successful_exercises"] = 0
        easy[band]["talks_words"] = 0
    with Session(engine) as session:
        _ensure_language(session, "it")
        stored = session.get(User, user.id)
        stored.lang_learning = "it"
        stored.lang_native = "en"
        session.add(stored)
        session.commit()
        apply_patch(
            session,
            {PlatformConfigKey.CEFR_MILESTONES.value: easy},
            admin_user_id=user.id,
        )

    with Session(engine) as session:
        _add_conversation_messages(
            session,
            user_id=user.id,
            language_code="it",
            messages=[("user", 1, None)],
        )
        session.commit()

    response = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    )
    assert response.status_code == 200
    body = response.json()
    # Any XP → A1, then empty A1 gates → A2, chained through C2.
    assert body["cefr"]["level"] == "C2"
    assert body["cefr"]["next_level"] is None

    reset_cache_for_tests()
    with Session(engine) as session:
        apply_patch(
            session,
            {PlatformConfigKey.CEFR_MILESTONES.value: None},
            admin_user_id=user.id,
        )


def test_cefr_does_not_demote_when_requirements_tighten(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    reset_cache_for_tests()
    easy = default_cefr_milestones()
    for band in easy:
        easy[band]["complete_all_words"] = False
        easy[band]["complete_all_lessons"] = False
        easy[band]["successful_exercises"] = 0
        easy[band]["talks_words"] = 0
    with Session(engine) as session:
        _ensure_language(session, "it")
        session.commit()  # settings are written on their own connection
        apply_patch(
            session,
            {PlatformConfigKey.CEFR_MILESTONES.value: easy},
            admin_user_id=user.id,
        )
        _add_conversation_messages(
            session,
            user_id=user.id,
            language_code="it",
            messages=[("user", 1, None)],
        )
        session.commit()

    first = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    ).json()
    assert first["cefr"]["level"] == "C2"

    reset_cache_for_tests()
    with Session(engine) as session:
        apply_patch(
            session,
            {PlatformConfigKey.CEFR_MILESTONES.value: None},
            admin_user_id=user.id,
        )

    second = client.get(
        "/api/v1/cefr-progress",
        headers=headers,
        params={"language_code": "it"},
    ).json()
    assert second["cefr"]["level"] == "C2"
