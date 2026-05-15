"""Lessons endpoints: recompute-srs, generate (auth)."""
import json
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select
from datetime import datetime, timedelta

from app.core.database import engine
from app.models.models import (
    Concept,
    ConceptTopic,
    Exercise,
    GrammarBreakdown,
    Language,
    Lemma,
    LemmaScript,
    LanguageScript,
    Script,
    Topic,
    User,
    UserLemmaScript,
    Lesson,
    UserTopic,
)
from app.models.enums import TopicShareStatus, TopicVisibility

FILTER_CONFIG = {
    "user_id": None,
    "visible_languages": "en",
    "topic_ids": None,
    "include_without_topic": True,
    "has_images": None,
    "has_audio": None,
    "is_complete": None,
    "search": None,
    "leitner_bins": None,
    "learning_status": None,
    "only_own_concepts": None,
}


def test_recompute_srs_requires_auth(client: TestClient):
    """POST /api/v1/lessons/recompute-srs without token returns 401 or 403."""
    response = client.post("/api/v1/lessons/recompute-srs")
    assert response.status_code in (401, 403)


def test_recompute_srs_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """POST /api/v1/lessons/recompute-srs with auth returns 200."""
    response = client.post(
        "/api/v1/lessons/recompute-srs",
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "updated_count" in data or "message" in data or "detail" in data or data == {}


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
        _ensure_learning_language_and_script(session, user.id)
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


def test_complete_lesson_requires_script_id_field(client: TestClient, auth_headers: dict, test_user):
    """POST /api/v1/lessons/complete requires script_id in each exercise."""
    user, _ = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        db_user.lang_learning = "en"
        session.add(db_user)
        session.commit()

    response = client.post(
        "/api/v1/lessons/complete",
        json={
            "user_id": user.id,
            "kind": "new",
            "exercises": [
                {
                    "lemma_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": "2026-01-01T10:00:00Z",
                    "end_time": "2026-01-01T10:00:10Z",
                }
            ],
            "user_lemmas": [],
        },
        headers=auth_headers,
    )
    assert response.status_code == 422


def test_complete_lesson_writes_user_lemma_script_exercise_link(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """Lesson completion writes script-level progress and exercise linkage."""
    user, _ = test_user
    lemma_id = None
    with Session(engine) as session:
        if session.get(Language, "en") is None:
            session.add(Language(code="en", name="English"))
            session.commit()
        if session.get(Script, 1) is None:
            session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
            session.commit()
        if session.get(LanguageScript, ("en", 1)) is None:
            session.add(
                LanguageScript(
                    language_code="en",
                    script_id=1,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

        db_user = session.get(User, user.id)
        db_user.lang_learning = "en"
        session.add(db_user)
        session.commit()

        concept = Concept(user_id=user.id, term="Hello")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            description="Greeting",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lemma_id = lemma.id

        if session.exec(
            select(LemmaScript).where(
                LemmaScript.lemma_id == lemma.id,
                LemmaScript.script_id == 1,
            )
        ).first() is None:
            session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text="Hello"))
            session.commit()

    assert lemma_id is not None

    response = client.post(
        "/api/v1/lessons/complete",
        json={
            "user_id": user.id,
            "kind": "new",
            "exercises": [
                {
                        "lemma_id": lemma_id,
                    "script_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": "2026-01-01T10:00:00Z",
                    "end_time": "2026-01-01T10:00:10Z",
                }
            ],
            "user_lemmas": [],
        },
        headers=auth_headers,
    )
    assert response.status_code == 200

    with Session(engine) as session:
        uls = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert uls is not None

        exercise = session.exec(
            select(Exercise).where(Exercise.user_lemma_script_id == uls.id)
        ).first()
        assert exercise is not None


def _ensure_learning_language_and_script(session: Session, user_id: int) -> None:
    if session.get(Language, "en") is None:
        session.add(Language(code="en", name="English"))
        session.commit()
    if session.get(Script, 1) is None:
        session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
        session.commit()
    if session.get(LanguageScript, ("en", 1)) is None:
        session.add(
            LanguageScript(
                language_code="en",
                script_id=1,
                is_default=True,
                learning_order=1,
            )
        )
        session.commit()
    db_user = session.get(User, user_id)
    db_user.lang_learning = "en"
    db_user.lang_native = "en"
    session.add(db_user)
    session.commit()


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


def _ensure_script_for_language(
    session: Session,
    *,
    language_code: str,
    script_id: int,
    script_code: str,
    script_name: str,
    learning_order: int,
    is_default: bool = False,
) -> None:
    if session.get(Language, language_code) is None:
        session.add(Language(code=language_code, name=language_code.upper()))
        session.commit()

    if session.get(Script, script_id) is None:
        session.add(Script(id=script_id, code=script_code, name=script_name, type="alphabet"))
        session.commit()

    language_script = session.get(LanguageScript, (language_code, script_id))
    if language_script is None:
        session.add(
            LanguageScript(
                language_code=language_code,
                script_id=script_id,
                is_default=is_default,
                learning_order=learning_order,
            )
        )
    else:
        language_script.learning_order = learning_order
        language_script.is_default = is_default
        session.add(language_script)
    session.commit()


def test_lesson_generate_auto_prioritizes_review_cards(client: TestClient, auth_headers: dict, test_user):
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _create_concept_unit(
            session,
            user.id,
            term="DueCard",
            with_user_lemma_script=True,
            next_review_at=now - timedelta(hours=1),
            leitner_bin=3,
        )
        _create_concept_unit(
            session,
            user.id,
            term="NewCard",
            with_user_lemma_script=False,
        )
        _create_concept_unit(
            session,
            user.id,
            term="PracticeCard",
            with_user_lemma_script=True,
            next_review_at=now + timedelta(hours=12),
            leitner_bin=2,
        )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "auto",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["effective_card_mode"] == "learned"
    assert (data.get("due_cards_count") or 0) > 0
    concept_ids = {c["concept_id"] for c in data.get("concepts", [])}
    assert len(concept_ids) >= 1


def test_lesson_generate_auto_falls_back_to_new_before_practice(client: TestClient, auth_headers: dict, test_user):
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _create_concept_unit(
            session,
            user.id,
            term="OnlyNewCard",
            with_user_lemma_script=False,
        )
        _create_concept_unit(
            session,
            user.id,
            term="OnlyPracticeCard",
            with_user_lemma_script=True,
            next_review_at=now + timedelta(hours=8),
            leitner_bin=2,
        )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "auto",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["effective_card_mode"] == "new"
    concepts = data.get("concepts", [])
    assert len(concepts) >= 1
    for concept in concepts:
        assert concept["learning_lemma"]["translation"] == "OnlyNewCard"


def test_lesson_generate_auto_skips_due_when_learning_status_new_only(
    client: TestClient, auth_headers: dict, test_user
):
    """Filter sheet 'new' only must not run the review branch (forced 'due') or report due counts."""
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {
        **FILTER_CONFIG,
        "only_own_concepts": True,
        "learning_status": "new",
    }

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _create_concept_unit(
            session,
            user.id,
            term="DueShouldBeSkipped",
            with_user_lemma_script=True,
            next_review_at=now - timedelta(hours=1),
            leitner_bin=3,
        )
        _create_concept_unit(
            session,
            user.id,
            term="NewShouldAppear",
            with_user_lemma_script=False,
        )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "auto",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["effective_card_mode"] == "new"
    assert data.get("due_cards_count", 0) == 0
    concepts = data.get("concepts", [])
    assert len(concepts) >= 1
    for concept in concepts:
        assert concept["learning_lemma"]["translation"] == "NewShouldAppear"


def test_lesson_generate_auto_falls_back_to_practice_with_requested_size(
    client: TestClient, auth_headers: dict, test_user
):
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        for idx in range(12):
            _create_concept_unit(
                session,
                user.id,
                term=f"PracticeOnly{idx}",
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
            "card_mode": "auto",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["effective_card_mode"] == "learned"
    assert data.get("due_cards_count", 0) == 0
    assert len(data.get("concepts", [])) == 10


def test_complete_lesson_learned_not_due_does_not_mutate_srs(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    now = datetime.utcnow()
    frozen_next_review = now + timedelta(hours=10)

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _, lemma_id = _create_concept_unit(
            session,
            user.id,
            term="SafePracticeCard",
            with_user_lemma_script=True,
            next_review_at=frozen_next_review,
            leitner_bin=4,
        )
        uls_before = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert uls_before is not None
        old_bin = uls_before.leitner_bin
        old_next_review_at = uls_before.next_review_at
        old_last_review = uls_before.last_review_time

    response = client.post(
        "/api/v1/lessons/complete",
        json={
            "user_id": user.id,
            "kind": "learned",
            "exercises": [
                {
                    "lemma_id": lemma_id,
                    "script_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": now.isoformat() + "Z",
                    "end_time": (now + timedelta(seconds=10)).isoformat() + "Z",
                }
            ],
            "user_lemmas": [],
        },
        headers=auth_headers,
    )
    assert response.status_code == 200

    with Session(engine) as session:
        uls_after = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert uls_after is not None
        assert uls_after.leitner_bin == old_bin
        assert uls_after.next_review_at == old_next_review_at
        assert uls_after.last_review_time == old_last_review

        lesson_rows = session.exec(
            select(Lesson).where(Lesson.user_id == user.id)
        ).all()
        assert len(lesson_rows) >= 1


def test_lesson_generate_new_prioritizes_lower_script_learning_order(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _ensure_script_for_language(
            session,
            language_code="en",
            script_id=1,
            script_code="latin",
            script_name="Latin",
            learning_order=1,
            is_default=True,
        )
        _ensure_script_for_language(
            session,
            language_code="en",
            script_id=2,
            script_code="latin_alt",
            script_name="Latin Alt",
            learning_order=2,
        )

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

    monkeypatch.setattr("app.services.lesson_generation_service.random.shuffle", _fake_shuffle)

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _ensure_script_for_language(
            session,
            language_code="en",
            script_id=1,
            script_code="latin",
            script_name="Latin",
            learning_order=1,
            is_default=True,
        )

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
        _ensure_learning_language_and_script(session, user.id)
        _ensure_script_for_language(
            session,
            language_code="en",
            script_id=1,
            script_code="latin",
            script_name="Latin",
            learning_order=1,
            is_default=True,
        )
        _ensure_script_for_language(
            session,
            language_code="en",
            script_id=2,
            script_code="latin_alt",
            script_name="Latin Alt",
            learning_order=2,
        )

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
        _ensure_learning_language_and_script(session, receiver.id)

        owner = User(
            username=f"owner_{receiver.id}",
            email=f"owner_{receiver.id}@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="en",
            full_name=None,
            image_url=None,
            leitner_interval_start=5,
            daily_goal=10,
        )
        session.add(owner)
        session.commit()
        session.refresh(owner)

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
        _ensure_learning_language_and_script(session, user.id)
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
        _ensure_learning_language_and_script(session, user.id)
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
