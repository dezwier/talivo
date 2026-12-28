"""Lesson generation (split from test_lessons.py)."""
import json
import uuid
from datetime import datetime, timedelta

from factories import ensure_script, learn_in, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicShareStatus, TopicVisibility, TopicWordType
from app.models.models import (
    Concept,
    ConceptTopic,
    GrammarBreakdown,
    Language,
    Lemma,
    LemmaScript,
    Topic,
    User,
    UserLemmaScript,
    UserTopic,
)
from tests.lessons.conftest import FILTER_CONFIG
from tests.lessons.helpers import (
    _create_concept_unit,
    _create_multilang_concept_unit,
)


def test_lesson_generate_requires_auth(client: TestClient):
    """POST /api/v1/lessons/generate without token returns 401 or 403."""
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": FILTER_CONFIG,
            "language": "en",
            "native_language": None,
            "max_n": 5,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
        },
    )
    assert response.status_code in (401, 403)



def test_lesson_generate_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """POST /api/v1/lessons/generate with auth returns 200 and concepts list."""
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": FILTER_CONFIG,
            "language": "en",
            "native_language": None,
            "max_n": 5,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "concepts" in data or "concept_ids" in data or isinstance(data, list)



def test_lesson_generate_embeds_cached_grammar_breakdown_on_learning_lemma(
    client: TestClient, auth_headers: dict, test_user
):
    """POST /api/v1/lessons/generate includes grammar_breakdown on learning_lemma when cached for native lang."""
    user, _ = test_user
    unique_term = f"GbLessonEmbed_{uuid.uuid4().hex[:10]}"

    with Session(engine) as session:
        learn_in(session, user.id)
        _concept_id, lemma_id = _create_concept_unit(
            session,
            user.id,
            term=unique_term,
            with_user_lemma_script=False,
        )
        db_user = session.get(User, user.id)
        session.add(
            GrammarBreakdown(
                lemma_id=lemma_id,
                explanation_language_code=db_user.lang_native,
                explanation=json.dumps(
                    [{"word_group": "lesson_gb", "explanation": "Lesson embed explanation."}],
                    ensure_ascii=False,
                ),
            )
        )
        session.commit()

    filter_config = {
        **FILTER_CONFIG,
        "only_own_concepts": True,
        "search": unique_term,
    }
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 5,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    concepts = response.json().get("concepts", [])
    assert len(concepts) >= 1
    match = next(
        (c for c in concepts if c.get("learning_lemma", {}).get("translation") == unique_term),
        None,
    )
    assert match is not None
    gb = match["learning_lemma"].get("grammar_breakdown")
    assert gb is not None
    assert gb["breakdown"][0]["word_group"] == "lesson_gb"
    assert gb["breakdown"][0]["explanation"] == "Lesson embed explanation."



def test_lesson_generate_new_prioritizes_studied_in_other_language(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """New lessons prefer concepts already studied in another language."""
    user, _ = test_user
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        for lang in ("en", "fr", "it"):
            if session.get(Language, lang) is None:
                session.add(Language(code=lang, name=lang.upper()))
        session.commit()
        for lang in ("en", "fr", "it"):
            ensure_script(session, lang, script_id=1)
        db_user = session.get(User, user.id)
        db_user.lang_learning = "it"
        db_user.lang_native = "en"
        session.add(db_user)
        session.commit()

        _create_multilang_concept_unit(
            session,
            user.id,
            term="StudiedInFr",
            languages={
                "en": {"with_user_lemma_script": False},
                "fr": {"with_user_lemma_script": True, "leitner_bin": 2},
                "it": {"with_user_lemma_script": False},
            },
        )
        _create_multilang_concept_unit(
            session,
            user.id,
            term="NewEverywhere",
            languages={
                "en": {"with_user_lemma_script": False},
                "it": {"with_user_lemma_script": False},
            },
        )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "it",
            "native_language": "en",
            "max_n": 1,
            "card_mode": "new",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    concepts = response.json().get("concepts", [])
    assert len(concepts) == 1
    assert concepts[0]["learning_lemma"]["translation"] == "StudiedInFr_it"



def test_lesson_generate_new_prioritizes_lower_script_learning_order(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        ensure_script(session, "en", script_id=2, code="latin_alt", name="Latin Alt", learning_order=2, is_default=False)

        for idx in range(2):
            _create_concept_unit(
                session,
                user.id,
                term=f"LowOrder{idx}",
                with_user_lemma_script=False,
                script_id=1,
            )
        for idx in range(3):
            _create_concept_unit(
                session,
                user.id,
                term=f"HighOrder{idx}",
                with_user_lemma_script=False,
                script_id=2,
            )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 2,
            "card_mode": "new",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    concepts = data.get("concepts", [])
    assert len(concepts) == 2
    returned_script_ids = {concept["learning_lemma"]["script_id"] for concept in concepts}
    assert returned_script_ids == {1}



def test_lesson_generate_new_shuffles_within_same_learning_order_group(
    client: TestClient,
    auth_headers: dict,
    test_user,
    monkeypatch,
):
    user, _ = test_user
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}
    shuffled_group_sizes: list[int] = []

    def _fake_shuffle(items: list) -> None:
        shuffled_group_sizes.append(len(items))
        items.reverse()

    monkeypatch.setattr("app.services.lesson_service.generation.random.shuffle", _fake_shuffle)

    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)

        for idx in range(3):
            _create_concept_unit(
                session,
                user.id,
                term=f"TieOrder{idx}",
                with_user_lemma_script=False,
                script_id=1,
            )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 2,
            "card_mode": "new",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    concepts = data.get("concepts", [])
    assert len(concepts) == 2
    returned_terms = {concept["learning_lemma"]["translation"] for concept in concepts}
    assert returned_terms.issubset({"TieOrder0", "TieOrder1", "TieOrder2"})
    assert any(size >= 3 for size in shuffled_group_sizes)



def test_lesson_generate_review_prioritizes_lower_script_learning_order(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {
        **FILTER_CONFIG,
        "only_own_concepts": True,
        "learning_status": "due",
    }

    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        ensure_script(session, "en", script_id=2, code="latin_alt", name="Latin Alt", learning_order=2, is_default=False)

        for idx in range(2):
            _create_concept_unit(
                session,
                user.id,
                term=f"ReviewLow{idx}",
                with_user_lemma_script=True,
                next_review_at=now - timedelta(hours=1),
                leitner_bin=1,
                script_id=1,
            )
        for idx in range(3):
            _create_concept_unit(
                session,
                user.id,
                term=f"ReviewHigh{idx}",
                with_user_lemma_script=True,
                next_review_at=now - timedelta(hours=1),
                leitner_bin=5,
                script_id=2,
            )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 2,
            "card_mode": "learned",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    concepts = data.get("concepts", [])
    assert len(concepts) == 2
    returned_script_ids = {concept["learning_lemma"]["script_id"] for concept in concepts}
    assert returned_script_ids == {1}



def test_lesson_generate_new_includes_shared_private_topic_for_receiver(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """Receiver can generate lessons from accepted private shared topics."""
    receiver, _ = test_user

    with Session(engine) as session:
        learn_in(session, receiver.id)

        owner = make_user(session, lang_learning="en")

        topic = Topic(name="SharedPrivateTopic", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.commit()
        session.refresh(topic)
        topic_id = topic.id

        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )

        session.add(
            UserTopic(
                user_id=receiver.id,
                topic_id=topic.id,
                owner=False,
                liked=False,
                subscribed=False,
                shared=True,
                share_status=TopicShareStatus.ACCEPTED.value,
            )
        )

        concept = Concept(user_id=owner.id, term="SharedCard")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))

        native_lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            description="SharedCard native",
            status="active",
            source="test",
        )
        learning_lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            description="SharedCard learning",
            status="active",
            source="test",
        )
        session.add(native_lemma)
        session.add(learning_lemma)
        session.commit()
        session.refresh(native_lemma)
        session.refresh(learning_lemma)

        session.add(LemmaScript(lemma_id=native_lemma.id, script_id=1, text="SharedCard"))
        session.add(LemmaScript(lemma_id=learning_lemma.id, script_id=1, text="SharedCard"))

        # Simulate old placeholder progress rows that used to hide shared cards from "new" mode.
        session.add(
            UserLemmaScript(
                user_id=receiver.id,
                lemma_id=learning_lemma.id,
                script_id=1,
                leitner_bin=0,
                next_review_at=None,
                last_review_time=None,
            )
        )
        session.commit()

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": {
                **FILTER_CONFIG,
                "topic_ids": str(topic_id),
                "include_without_topic": False,
            },
            "language": "en",
            "native_language": "en",
            "max_n": 5,
            "card_mode": "new",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    terms = {concept["learning_lemma"]["translation"] for concept in data.get("concepts", [])}
    assert "SharedCard" in terms



def test_lesson_generate_practice_excludes_due_and_graduated(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """Practice mode only returns learned (bin 1–9), not-due cards."""
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        learn_in(session, user.id)
        _create_concept_unit(
            session,
            user.id,
            term="PracticeDueExclude",
            with_user_lemma_script=True,
            next_review_at=now - timedelta(hours=1),
            leitner_bin=2,
        )
        _create_concept_unit(
            session,
            user.id,
            term="PracticeGraduatedExclude",
            with_user_lemma_script=True,
            next_review_at=now + timedelta(days=30),
            leitner_bin=10,
        )
        for idx in range(3):
            _create_concept_unit(
                session,
                user.id,
                term=f"PracticeEligible{idx}",
                with_user_lemma_script=True,
                next_review_at=now + timedelta(hours=6 + idx),
                leitner_bin=2,
            )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "practice",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    terms = {c["learning_lemma"]["translation"] for c in data.get("concepts", [])}
    assert "PracticeDueExclude" not in terms
    assert "PracticeGraduatedExclude" not in terms
    assert terms == {
        "PracticeEligible0",
        "PracticeEligible1",
        "PracticeEligible2",
    }



def test_lesson_generate_practice_samples_full_pool_when_some_cards_are_due(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """Practice status must not collapse to overdue-only selection."""
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {
        **FILTER_CONFIG,
        "only_own_concepts": True,
        "learning_status": "practiced,graduated",
    }

    with Session(engine) as session:
        learn_in(session, user.id)
        for idx in range(2):
            _create_concept_unit(
                session,
                user.id,
                term=f"PracticeDue{idx}",
                with_user_lemma_script=True,
                next_review_at=now - timedelta(hours=1),
                leitner_bin=2,
            )
        for idx in range(12):
            _create_concept_unit(
                session,
                user.id,
                term=f"PracticeNotDue{idx}",
                with_user_lemma_script=True,
                next_review_at=now + timedelta(hours=6 + idx),
                leitner_bin=2,
            )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "learned",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    concepts = data.get("concepts", [])
    assert len(concepts) == 10
    terms = {c["learning_lemma"]["translation"] for c in concepts}
    assert any(t.startswith("PracticeNotDue") for t in terms)


def test_lesson_generate_new_respects_max_n_for_large_pool(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """Generate hydrates at most max_n cards even when many concepts match."""
    user, _ = test_user
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        learn_in(session, user.id)
        for idx in range(25):
            _create_concept_unit(
                session,
                user.id,
                term=f"PoolCard{idx:02d}",
                with_user_lemma_script=False,
            )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 4,
            "card_mode": "new",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    concepts = data.get("concepts", [])
    assert len(concepts) == 4
    assert data.get("filtered_concepts_count") >= 25
    assert data.get("concepts_without_cards_count") >= 25


def _put_in_deck(session: Session, concept_id: int, name: str, position: int | None) -> None:
    topic = session.exec(select(Topic).where(Topic.name == name)).first()
    if topic is None:
        topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add(topic)
        session.flush()
    session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id, position=position))
    session.commit()


def _new_lesson_terms(client: TestClient, auth_headers: dict, max_n: int) -> list[str]:
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": {**FILTER_CONFIG, "only_own_concepts": True},
            "language": "en",
            "native_language": "en",
            "max_n": max_n,
            "card_mode": "new",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    return [c["learning_lemma"]["translation"] for c in response.json().get("concepts", [])]


def test_new_cards_come_in_pack_order(client: TestClient, auth_headers: dict, test_user):
    user, _ = test_user
    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        for term, position in (("PackThird", 3), ("PackFirst", 1), ("PackSecond", 2)):
            concept_id, _ = _create_concept_unit(
                session, user.id, term=term, with_user_lemma_script=False, script_id=1
            )
            _put_in_deck(session, concept_id, "A1.1 Vocab", position)

    assert set(_new_lesson_terms(client, auth_headers, 2)) == {"PackFirst", "PackSecond"}


def test_pack_cards_come_before_unordered_cards(client: TestClient, auth_headers: dict, test_user):
    user, _ = test_user
    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        for term, deck, position in (
            ("LooseOne", "My holiday words", None),
            ("InPack", "A1.1 Vocab", 9),
            ("LooseTwo", "My holiday words", None),
        ):
            concept_id, _ = _create_concept_unit(
                session, user.id, term=term, with_user_lemma_script=False, script_id=1
            )
            _put_in_deck(session, concept_id, deck, position)

    assert _new_lesson_terms(client, auth_headers, 1) == ["InPack"]


def test_lesson_generate_counts_one_card_per_script(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """A word written in two scripts is two cards (each has its own Leitner bin):
    filtered_cards_count says so next to filtered_concepts_count, and follows the script filter."""
    user, _ = test_user
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        ensure_script(session, "en", script_id=2, code="latin_alt", name="Latin Alt", learning_order=2, is_default=False)
        for idx in range(3):
            _concept_id, lemma_id = _create_concept_unit(
                session,
                user.id,
                term=f"TwoScripts{idx}",
                with_user_lemma_script=False,
                script_id=1,
            )
            session.add(LemmaScript(lemma_id=lemma_id, script_id=2, text=f"TwoScriptsAlt{idx}"))
        session.commit()

    def generate(**extra):
        response = client.post(
            "/api/v1/lessons/generate",
            json={
                "filter_config": filter_config,
                "language": "en",
                "native_language": "en",
                "max_n": 1,
                "card_mode": "new",
                **extra,
            },
            headers=auth_headers,
        )
        assert response.status_code == 200
        return response.json()

    both = generate()
    assert both["filtered_concepts_count"] == 3
    assert both["filtered_cards_count"] == 6

    one = generate(learning_script_codes=["latin_alt"])
    assert one["filtered_concepts_count"] == 3
    assert one["filtered_cards_count"] == 3


def _shuffle_to_reverse_alphabet(monkeypatch) -> None:
    """Make the lesson's shuffles put cards in reverse alphabetical order, so a test can see them."""

    def _fake_shuffle(items: list) -> None:
        items.sort(key=lambda unit: unit["lemma_script"].text, reverse=True)

    monkeypatch.setattr("app.services.lesson_service.generation.random.shuffle", _fake_shuffle)


def _lesson_terms(client: TestClient, auth_headers: dict, card_mode: str, filter_config: dict) -> list[str]:
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": card_mode,
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    return [concept["learning_lemma"]["translation"] for concept in response.json()["concepts"]]


def test_review_shuffles_its_cards_across_scripts(client: TestClient, auth_headers: dict, test_user, monkeypatch):
    """A review mixes its cards: those of the first script do not all come before the others."""
    user, _ = test_user
    now = datetime.utcnow()
    _shuffle_to_reverse_alphabet(monkeypatch)

    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        ensure_script(session, "en", script_id=2, code="latin_alt", name="Latin Alt", learning_order=2, is_default=False)
        for term, script_id in (("MixA", 1), ("MixB", 2), ("MixC", 1), ("MixD", 2), ("MixE", 2)):
            _concept_id, lemma_id = _create_concept_unit(
                session,
                user.id,
                term=term,
                with_user_lemma_script=True,
                next_review_at=now - timedelta(hours=1),
                leitner_bin=2,
                script_id=script_id,
            )
            if script_id != 1:
                # The native side reads the default script: a card needs a text in it to be asked.
                session.add(LemmaScript(lemma_id=lemma_id, script_id=1, text=f"{term} plain"))
        session.commit()

    terms = _lesson_terms(client, auth_headers, "learned", {**FILTER_CONFIG, "only_own_concepts": True})
    assert terms == ["MixE", "MixD", "MixC", "MixB", "MixA"]


def test_practice_shuffles_a_pool_smaller_than_the_lesson(
    client: TestClient, auth_headers: dict, test_user, monkeypatch
):
    """A practice with fewer cards than it has room for still shuffles them."""
    user, _ = test_user
    now = datetime.utcnow()
    _shuffle_to_reverse_alphabet(monkeypatch)

    with Session(engine) as session:
        learn_in(session, user.id)
        for term in ("PoolA", "PoolB", "PoolC"):
            _create_concept_unit(
                session,
                user.id,
                term=term,
                with_user_lemma_script=True,
                next_review_at=now + timedelta(hours=6),
                leitner_bin=2,
            )

    terms = _lesson_terms(client, auth_headers, "practice", {**FILTER_CONFIG, "only_own_concepts": True})
    assert terms == ["PoolC", "PoolB", "PoolA"]
