"""Dictionary endpoint tests."""
import json
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, GrammarBreakdown, Language, LanguageScript, Lemma, LemmaScript, LemmaWord, Script

# Minimal filter_config for dictionary requests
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


def test_dictionary_post_returns_200(client: TestClient):
    """POST /api/v1/dictionary with filter returns 200 and concepts/lemmas."""
    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": FILTER_CONFIG,
            "page": 1,
            "page_size": 20,
            "sort_by": "alphabetical",
        },
    )
    assert response.status_code == 200
    data = response.json()
    assert "items" in data
    assert "total" in data
    assert isinstance(data["items"], list)


def test_dictionary_post_includes_entry_kind_and_lemma_word(
    client: TestClient,
    test_user,
):
    user, _ = test_user
    unique_suffix = uuid.uuid4().hex[:8]
    unique_term = f"woord_{unique_suffix}"
    language_code = "en"

    with Session(engine) as session:
        if session.get(Language, language_code) is None:
            session.add(Language(code=language_code, name="English"))
            session.commit()

        default_language_script = session.exec(
            select(LanguageScript)
            .where(LanguageScript.language_code == language_code)
            .where(LanguageScript.is_default == True)  # noqa: E712
            .order_by(LanguageScript.learning_order.asc())
        ).first()

        script_id = default_language_script.script_id if default_language_script else 4000 + int(unique_suffix[:4], 16)
        if default_language_script is None and session.get(Script, script_id) is None:
            session.add(Script(id=script_id, code=f"latin_{unique_suffix}", name="Latin", type="alphabet"))
            session.commit()

        if default_language_script is None and session.get(LanguageScript, (language_code, script_id)) is None:
            session.add(
                LanguageScript(
                    language_code=language_code,
                    script_id=script_id,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

        concept = Concept(user_id=user.id, term=unique_term)
        session.add(concept)
        session.flush()
        lemma = Lemma(
            concept_id=concept.id,
            language_code=language_code,
            entry_kind="word",
            description="A test noun.",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.flush()
        session.add(
            LemmaScript(
                lemma_id=lemma.id,
                script_id=script_id,
                text=unique_term,
                is_default=True,
                user_id=user.id,
            )
        )
        session.add(
            LemmaWord(
                lemma_id=lemma.id,
                pos="noun",
                gender="masculine",
                article="de",
                example_sentence="De woordzin is kort.",
            )
        )
        session.commit()

    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": {
                "user_id": user.id,
                "visible_languages": language_code,
                "topic_ids": None,
                "include_without_topic": True,
                "has_images": None,
                "has_audio": None,
                "is_complete": None,
                "search": unique_term,
                "leitner_bins": None,
                "learning_status": None,
                "only_own_concepts": True,
            },
            "page": 1,
            "page_size": 20,
            "sort_by": "alphabetical",
        },
    )

    assert response.status_code == 200
    data = response.json()
    assert isinstance(data["items"], list)
    assert data["items"], "Expected seeded dictionary item to be returned"
    matching_items = [
        item
        for item in data["items"]
        if item.get("concept_term", "").lower() == unique_term.lower()
    ]
    assert matching_items, "Expected seeded concept in dictionary payload"
    assert matching_items[0].get("lemmas"), "Expected seeded lemma list for concept"
    seeded_lemma = matching_items[0]["lemmas"][0]
    assert seeded_lemma["entry_kind"] == "word"
    assert seeded_lemma["lemma_word"] is not None
    assert seeded_lemma["lemma_word"]["gender"] == "masculine"
    assert seeded_lemma["lemma_word"]["article"] == "de"
    assert seeded_lemma["lemma_word"]["pos"] == "noun"
    assert seeded_lemma["lemma_word"]["example_sentence"] == "De woordzin is kort."


def test_dictionary_post_embeds_cached_grammar_breakdown(
    client: TestClient,
    test_user,
):
    """Authenticated POST /dictionary includes grammar_breakdown on lemmas when cached for lang_native."""
    user, headers = test_user
    unique_suffix = uuid.uuid4().hex[:8]
    unique_term = f"phrase_gb_{unique_suffix}"
    language_code = "en"

    with Session(engine) as session:
        if session.get(Language, language_code) is None:
            session.add(Language(code=language_code, name="English"))
            session.commit()

        default_language_script = session.exec(
            select(LanguageScript)
            .where(LanguageScript.language_code == language_code)
            .where(LanguageScript.is_default == True)  # noqa: E712
            .order_by(LanguageScript.learning_order.asc())
        ).first()

        script_id = default_language_script.script_id if default_language_script else 5000 + int(unique_suffix[:4], 16)
        if default_language_script is None and session.get(Script, script_id) is None:
            session.add(Script(id=script_id, code=f"latin_gb_{unique_suffix}", name="Latin", type="alphabet"))
            session.commit()

        if default_language_script is None and session.get(LanguageScript, (language_code, script_id)) is None:
            session.add(
                LanguageScript(
                    language_code=language_code,
                    script_id=script_id,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

        concept = Concept(user_id=user.id, term=unique_term)
        session.add(concept)
        session.flush()
        lemma = Lemma(
            concept_id=concept.id,
            language_code=language_code,
            entry_kind="phrase",
            description="Desc",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.flush()
        session.add(
            LemmaScript(
                lemma_id=lemma.id,
                script_id=script_id,
                text=unique_term,
                is_default=True,
                user_id=user.id,
            )
        )
        session.add(
            GrammarBreakdown(
                lemma_id=lemma.id,
                explanation_language_code=user.lang_native,
                explanation=json.dumps(
                    [
                        {"word_group": "hello", "explanation": "A cached explanation."},
                    ],
                    ensure_ascii=False,
                ),
            )
        )
        session.commit()

    response = client.post(
        "/api/v1/dictionary",
        headers=headers,
        json={
            "filter_config": {
                "user_id": user.id,
                "visible_languages": language_code,
                "topic_ids": None,
                "include_without_topic": True,
                "has_images": None,
                "has_audio": None,
                "is_complete": None,
                "search": unique_term,
                "leitner_bins": None,
                "learning_status": None,
                "only_own_concepts": True,
            },
            "page": 1,
            "page_size": 20,
            "sort_by": "alphabetical",
        },
    )

    assert response.status_code == 200
    data = response.json()
    matching_items = [
        item
        for item in data["items"]
        if item.get("concept_term", "").lower() == unique_term.lower()
    ]
    assert matching_items
    seeded_lemma = matching_items[0]["lemmas"][0]
    gb = seeded_lemma.get("grammar_breakdown")
    assert gb is not None
    assert gb["breakdown"][0]["word_group"] == "hello"
    assert gb["breakdown"][0]["explanation"] == "A cached explanation."


def test_dictionary_topic_counts_groups_topics(client: TestClient, test_user):
    from app.models.models import ConceptTopic, Topic, UserTopic
    from app.models.enums import TopicShareStatus, TopicVisibility

    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        topic_a = Topic(name=f"counts_a_{suffix}", visibility=TopicVisibility.PRIVATE)
        topic_b = Topic(name=f"counts_b_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic_a)
        session.add(topic_b)
        session.commit()
        session.refresh(topic_a)
        session.refresh(topic_b)
        session.add(
            UserTopic(
                user_id=user.id,
                topic_id=topic_a.id,
                owner=True,
                share_status=TopicShareStatus.ACCEPTED.value,
            )
        )
        session.add(
            UserTopic(
                user_id=user.id,
                topic_id=topic_b.id,
                owner=True,
                share_status=TopicShareStatus.ACCEPTED.value,
            )
        )
        concept_a = Concept(user_id=user.id, term=f"a_{suffix}")
        concept_b1 = Concept(user_id=user.id, term=f"b1_{suffix}")
        concept_b2 = Concept(user_id=user.id, term=f"b2_{suffix}")
        session.add(concept_a)
        session.add(concept_b1)
        session.add(concept_b2)
        session.commit()
        session.refresh(concept_a)
        session.refresh(concept_b1)
        session.refresh(concept_b2)
        session.add(ConceptTopic(concept_id=concept_a.id, topic_id=topic_a.id))
        session.add(ConceptTopic(concept_id=concept_b1.id, topic_id=topic_b.id))
        session.add(ConceptTopic(concept_id=concept_b2.id, topic_id=topic_b.id))
        session.commit()
        topic_a_id = topic_a.id
        topic_b_id = topic_b.id

    response = client.post(
        "/api/v1/dictionary/topic-counts",
        json={
            "items": [
                {"topic_id": topic_a_id, "user_id": user.id},
                {"topic_id": topic_b_id, "user_id": user.id},
            ],
            "visible_language_codes": ["en"],
        },
        headers=headers,
    )
    assert response.status_code == 200
    counts = response.json()["counts"]
    assert counts[str(topic_a_id)] == 1
    assert counts[str(topic_b_id)] == 2
