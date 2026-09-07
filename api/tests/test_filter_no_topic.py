"""Topic filter semantics for no-topic-only selection and no-topic counts."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicShareStatus, TopicVisibility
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
    UserTopic,
)
from app.schemas.filter import FilterConfig
from app.services.filter_service.queries import build_filtered_query, count_concepts_without_topic
from app.services.filter_service.parsing import parse_topic_ids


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


def _add_lemma(session: Session, *, concept_id: int, user_id: int, term: str, script_id: int) -> None:
    lemma = Lemma(
        concept_id=concept_id,
        language_code="en",
        description=term,
        status="active",
        source="test",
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


def test_parse_topic_ids_empty_string_is_explicit_empty():
    assert parse_topic_ids("") == []
    assert parse_topic_ids("   ") == []


def test_parse_topic_ids_none_means_no_topic_filter():
    assert parse_topic_ids(None) is None


def test_apply_topic_filter_empty_list_include_without_topic_only_no_topic(
    test_user,
):
    """topic_ids='' + include_without_topic matches dictionary/learn no-topic-only."""
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    no_topic_term = f"notopic_{suffix}"
    in_topic_term = f"intopic_{suffix}"

    with Session(engine) as session:
        script_id = _ensure_en_script(session, user)

        no_topic_concept = Concept(user_id=user.id, term=no_topic_term)
        session.add(no_topic_concept)
        session.flush()
        _add_lemma(
            session,
            concept_id=no_topic_concept.id,
            user_id=user.id,
            term=no_topic_term,
            script_id=script_id,
        )

        topic = Topic(name=f"Deck_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=user.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )

        in_topic_concept = Concept(user_id=user.id, term=in_topic_term)
        session.add(in_topic_concept)
        session.flush()
        session.add(ConceptTopic(concept_id=in_topic_concept.id, topic_id=topic.id))
        _add_lemma(
            session,
            concept_id=in_topic_concept.id,
            user_id=user.id,
            term=in_topic_term,
            script_id=script_id,
        )
        session.commit()

        query = build_filtered_query(
            FilterConfig(
                user_id=user.id,
                visible_languages="en",
                topic_ids="",
                include_without_topic=True,
                only_own_concepts=True,
            )
        )
        terms = {row.term for row in session.exec(query).all()}

    assert terms == {no_topic_term}


def test_count_concepts_without_topic_excludes_assigned_concepts(test_user):
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]

    with Session(engine) as session:
        script_id = _ensure_en_script(session, user)

        lone = Concept(user_id=user.id, term=f"lonely_{suffix}")
        session.add(lone)
        session.flush()
        _add_lemma(
            session,
            concept_id=lone.id,
            user_id=user.id,
            term=f"lonely_{suffix}",
            script_id=script_id,
        )

        topic = Topic(name=f"Cnt_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=user.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
        assigned = Concept(user_id=user.id, term=f"assigned_{suffix}")
        session.add(assigned)
        session.flush()
        session.add(ConceptTopic(concept_id=assigned.id, topic_id=topic.id))
        _add_lemma(
            session,
            concept_id=assigned.id,
            user_id=user.id,
            term=f"assigned_{suffix}",
            script_id=script_id,
        )
        session.commit()

        count = count_concepts_without_topic(
            session,
            FilterConfig(
                user_id=user.id,
                visible_languages="en",
                only_own_concepts=True,
            ),
        )

    assert count == 1


def test_dictionary_returns_total_concepts_without_topic(
    client: TestClient,
    test_user,
):
    user, headers = test_user
    user_id = user.id
    suffix = uuid.uuid4().hex[:8]

    with Session(engine) as session:
        db_user = session.get(User, user_id)
        script_id = _ensure_en_script(session, db_user)

        no_topic_term = f"dict_notopic_{suffix}"
        concept = Concept(user_id=user_id, term=no_topic_term)
        session.add(concept)
        session.flush()
        _add_lemma(
            session,
            concept_id=concept.id,
            user_id=user_id,
            term=no_topic_term,
            script_id=script_id,
        )
        session.commit()

    response = client.post(
        "/api/v1/dictionary",
        headers=headers,
        json={
            "filter_config": {
                "user_id": user_id,
                "visible_languages": "en",
                "topic_ids": "",
                "include_without_topic": True,
                "only_own_concepts": True,
            },
            "page": 1,
            "page_size": 50,
            "sort_by": "alphabetical",
        },
    )
    assert response.status_code == 200
    data = response.json()
    assert data.get("total_concepts_without_topic") is None

    facet = client.post(
        "/api/v1/dictionary/facet-counts",
        headers=headers,
        json={
            "filter_config": {
                "user_id": user_id,
                "visible_languages": "en",
                "only_own_concepts": True,
            },
        },
    )
    assert facet.status_code == 200
    assert facet.json().get("total_concepts_without_topic") == 1
    terms = {item.get("concept_term") for item in data.get("items", [])}
    assert no_topic_term in terms


def test_lesson_generate_empty_topic_ids_include_without_topic_only_no_topic(
    client: TestClient,
    test_user,
):
    user, headers = test_user
    user_id = user.id
    suffix = uuid.uuid4().hex[:8]
    no_topic_term = f"lesson_notopic_{suffix}"
    in_topic_term = f"lesson_intopic_{suffix}"

    with Session(engine) as session:
        db_user = session.get(User, user_id)
        script_id = _ensure_en_script(session, db_user)

        no_topic_concept = Concept(user_id=user_id, term=no_topic_term)
        session.add(no_topic_concept)
        session.flush()
        _add_lemma(
            session,
            concept_id=no_topic_concept.id,
            user_id=user_id,
            term=no_topic_term,
            script_id=script_id,
        )

        topic = Topic(name=f"LessonDeck_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=user_id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
        in_topic_concept = Concept(user_id=user_id, term=in_topic_term)
        session.add(in_topic_concept)
        session.flush()
        session.add(ConceptTopic(concept_id=in_topic_concept.id, topic_id=topic.id))
        _add_lemma(
            session,
            concept_id=in_topic_concept.id,
            user_id=user_id,
            term=in_topic_term,
            script_id=script_id,
        )
        session.commit()

    response = client.post(
        "/api/v1/lessons/generate",
        headers=headers,
        json={
            "filter_config": {
                "user_id": user_id,
                "visible_languages": "en",
                "topic_ids": "",
                "include_without_topic": True,
                "only_own_concepts": True,
            },
            "language": "en",
            "native_language": "en",
            "max_n": 20,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
            "card_mode": "new",
        },
    )
    assert response.status_code == 200
    concepts = response.json().get("concepts", [])
    terms = {
        (
            c.get("term")
            or c.get("learning_lemma", {}).get("translation")
            or ""
        ).lower()
        for c in concepts
    }
    assert no_topic_term.lower() in terms
    assert in_topic_term.lower() not in terms
    assert len(concepts) == 1


def test_subset_keeps_cards_outside_available_topic_list(test_user):
    """Deselecting a visible deck must not drop cards on unknown topics."""
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    kept_term = f"kept_{suffix}"
    dropped_term = f"dropped_{suffix}"
    unknown_term = f"unknown_{suffix}"

    with Session(engine) as session:
        script_id = _ensure_en_script(session, user)

        kept_topic = Topic(name=f"Kept_{suffix}", visibility=TopicVisibility.PRIVATE)
        dropped_topic = Topic(
            name=f"Dropped_{suffix}", visibility=TopicVisibility.PRIVATE
        )
        unknown_topic = Topic(
            name=f"Unknown_{suffix}", visibility=TopicVisibility.PRIVATE
        )
        session.add(kept_topic)
        session.add(dropped_topic)
        session.add(unknown_topic)
        session.flush()

        for topic in (kept_topic, dropped_topic):
            session.add(
                UserTopic(
                    user_id=user.id,
                    topic_id=topic.id,
                    owner=True,
                    liked=False,
                    subscribed=False,
                    shared=False,
                    share_status=TopicShareStatus.NONE.value,
                )
            )

        kept = Concept(user_id=user.id, term=kept_term)
        dropped = Concept(user_id=user.id, term=dropped_term)
        unknown = Concept(user_id=user.id, term=unknown_term)
        session.add(kept)
        session.add(dropped)
        session.add(unknown)
        session.flush()
        session.add(ConceptTopic(concept_id=kept.id, topic_id=kept_topic.id))
        session.add(ConceptTopic(concept_id=dropped.id, topic_id=dropped_topic.id))
        session.add(ConceptTopic(concept_id=unknown.id, topic_id=unknown_topic.id))
        for concept, term in (
            (kept, kept_term),
            (dropped, dropped_term),
            (unknown, unknown_term),
        ):
            _add_lemma(
                session,
                concept_id=concept.id,
                user_id=user.id,
                term=term,
                script_id=script_id,
            )
        session.commit()

        query = build_filtered_query(
            FilterConfig(
                user_id=user.id,
                visible_languages="en",
                topic_ids=str(kept_topic.id),
                available_topic_ids=f"{kept_topic.id},{dropped_topic.id}",
                include_without_topic=True,
                only_own_concepts=True,
            )
        )
        terms = {row.term for row in session.exec(query).all()}

    assert kept_term in terms
    assert unknown_term in terms
    assert dropped_term not in terms
