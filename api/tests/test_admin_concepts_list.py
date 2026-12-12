"""Admin concept list and dimensions endpoints."""
from datetime import datetime

from factories import admin_headers, ensure_lang
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.language import Language
from app.models.models import Concept, Lemma, Topic, User
from app.services.admin_concept_service import resolve_concept_ids_for_admin_filters


def test_admin_concepts_list_requires_admin(client: TestClient, auth_headers: dict):
    response = client.get("/api/v1/admin/concepts", headers=auth_headers)
    assert response.status_code == 403


def test_admin_concepts_list_filters_and_sort(client: TestClient):
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()
        ensure_lang(session, "fr", "French")

        headers = admin_headers(session, id=1)
        if session.get(User, 2) is None:
            session.add(
                User(
                    id=2,
                    username="admin_concepts_user2",
                    email="admin_concepts_user2@example.com",
                    lang_native="en",
                    lang_learning="",
                )
            )
            session.flush()

        concept_a = Concept(
            user_id=1,
            term="Alpha card",
            cefr="A1",
            word_type="noun",
            created_at=datetime(2024, 6, 1, 12, 0, 0),
        )
        concept_b = Concept(
            user_id=2,
            term="Beta card",
            cefr="B1",
            word_type="verb",
            created_at=datetime(2024, 6, 3, 12, 0, 0),
        )
        session.add(concept_a)
        session.add(concept_b)
        session.flush()
        session.add(
            Lemma(concept_id=concept_a.id, language_code="en", entry_kind="word")
        )
        session.add(
            Lemma(concept_id=concept_b.id, language_code="fr", entry_kind="phrase")
        )
        session.commit()
        concept_a_id = concept_a.id

    response = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-06-01",
            "to": "2024-06-30",
            "entry_kind": "word",
            "cefr": "A1",
            "word_type": "noun",
            "language": "en",
            "term_contains": "alpha",
            "description_contains": "",
            "sort_by": "term",
            "sort_dir": "asc",
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 1
    assert len(data["items"]) == 1
    item = data["items"][0]
    assert item["id"] == concept_a_id
    assert item["term"] == "Alpha card"
    assert item["lemma_count"] == 1
    assert item["cefr"] == "A1"
    assert item["word_type"] == "noun"
    assert len(item["lemmas"]) == 1
    assert item["lemmas"][0]["language_code"] == "en"


def test_admin_concepts_list_description_filter(client: TestClient):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        concept = Concept(
            user_id=1,
            term="UniqueTermXYZ",
            description="OnlyThisDescriptionABC",
            created_at=datetime(2024, 7, 1, 12, 0, 0),
        )
        session.add(concept)
        session.commit()

    response = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-07-01",
            "to": "2024-07-31",
            "description_contains": "OnlyThisDescription",
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 1
    assert data["items"][0]["term"] == "UniqueTermXYZ"

    response2 = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-07-01",
            "to": "2024-07-31",
            "term_contains": "UniqueTermXYZ",
            "description_contains": "WrongDesc",
        },
        headers=headers,
    )
    assert response2.json()["total"] == 0


def test_admin_concepts_list_topic_filter(client: TestClient):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        topic_a = Topic(name="Filter Topic A", icon="🍎")
        topic_b = Topic(name="Filter Topic B", icon="📘")
        session.add(topic_a)
        session.add(topic_b)
        session.flush()
        concept_a = Concept(
            user_id=1,
            term="In topic A",
            created_at=datetime(2024, 9, 1, 12, 0, 0),
        )
        concept_b = Concept(
            user_id=1,
            term="In topic B",
            created_at=datetime(2024, 9, 2, 12, 0, 0),
        )
        session.add(concept_a)
        session.add(concept_b)
        session.flush()
        session.add(ConceptTopic(concept_id=concept_a.id, topic_id=topic_a.id))
        session.add(ConceptTopic(concept_id=concept_b.id, topic_id=topic_b.id))
        session.commit()
        topic_a_id = topic_a.id
        topic_b_id = topic_b.id

    response = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-09-01",
            "to": "2024-09-30",
            "topic_id": topic_a_id,
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 1
    assert data["items"][0]["term"] == "In topic A"

    response2 = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-09-01",
            "to": "2024-09-30",
            "topic_id": [topic_a_id, topic_b_id],
        },
        headers=headers,
    )
    assert response2.status_code == 200
    assert response2.json()["total"] == 2


def test_admin_concepts_list_has_image_filter(client: TestClient, monkeypatch):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        concept_with = Concept(
            user_id=1,
            term="With image",
            created_at=datetime(2024, 10, 1, 12, 0, 0),
        )
        concept_without = Concept(
            user_id=1,
            term="Without image",
            created_at=datetime(2024, 10, 2, 12, 0, 0),
        )
        session.add(concept_with)
        session.add(concept_without)
        session.commit()
        with_id = concept_with.id
        without_id = concept_without.id

    monkeypatch.setattr(
        "app.services.admin_concept_service.get_concept_ids_with_images",
        lambda: {with_id},
    )

    response = client.get(
        "/api/v1/admin/concepts",
        params={"from": "2024-10-01", "to": "2024-10-31", "has_image": 1},
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 1
    assert data["items"][0]["id"] == with_id

    response2 = client.get(
        "/api/v1/admin/concepts",
        params={"from": "2024-10-01", "to": "2024-10-31", "has_image": 0},
        headers=headers,
    )
    assert response2.status_code == 200
    assert response2.json()["total"] == 1
    assert response2.json()["items"][0]["id"] == without_id


def test_admin_concepts_list_topic_visibility_filter(client: TestClient):
    from app.models.enums import TopicVisibility

    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        public_topic = Topic(name="Public deck", visibility=TopicVisibility.PUBLIC)
        private_topic = Topic(name="Private deck", visibility=TopicVisibility.PRIVATE)
        session.add(public_topic)
        session.add(private_topic)
        session.flush()
        concept_public = Concept(
            user_id=1,
            term="Public topic card",
            created_at=datetime(2024, 11, 1, 12, 0, 0),
        )
        concept_private = Concept(
            user_id=1,
            term="Private topic card",
            created_at=datetime(2024, 11, 2, 12, 0, 0),
        )
        session.add(concept_public)
        session.add(concept_private)
        session.flush()
        session.add(ConceptTopic(concept_id=concept_public.id, topic_id=public_topic.id))
        session.add(ConceptTopic(concept_id=concept_private.id, topic_id=private_topic.id))
        session.commit()
        public_id = concept_public.id
        private_id = concept_private.id

    response = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-11-01",
            "to": "2024-11-30",
            "topic_visibility": "public",
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 1
    assert data["items"][0]["id"] == public_id

    response2 = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-11-01",
            "to": "2024-11-30",
            "topic_visibility": "private",
        },
        headers=headers,
    )
    assert response2.status_code == 200
    assert response2.json()["total"] == 1
    assert response2.json()["items"][0]["id"] == private_id


def test_admin_update_concept_topics(client: TestClient):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        topic_a = Topic(name="Topic A", icon="🍎")
        topic_b = Topic(name="Topic B", icon="📘")
        session.add(topic_a)
        session.add(topic_b)
        session.flush()
        concept = Concept(user_id=1, term="Topic test")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic_a.id))
        session.commit()
        concept_id = concept.id
        topic_a_id = topic_a.id
        topic_b_id = topic_b.id

    response = client.patch(
        f"/api/v1/admin/concepts/{concept_id}",
        json={
            "term": "Topic test",
            "description": None,
            "example_sentence": None,
            "cefr": None,
            "word_type": None,
            "attribution": None,
            "topic_ids": [topic_b_id],
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert [t["id"] for t in data["topics"]] == [topic_b_id]

    with Session(engine) as session:
        links = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
        assert [link.topic_id for link in links] == [topic_b_id]
        assert topic_a_id not in {link.topic_id for link in links}


def test_admin_topics_list(client: TestClient):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        session.add(Topic(name="Zulu deck", icon="🦓"))
        session.commit()

    response = client.get("/api/v1/admin/topics", headers=headers)
    assert response.status_code == 200
    names = [item["name"] for item in response.json()["items"]]
    assert "Zulu deck" in names


def test_admin_update_concept_regenerates_lemmas(client: TestClient, monkeypatch):
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()
        headers = admin_headers(session, id=1)
        concept = Concept(
            user_id=1,
            term="Original",
            description="Old desc",
            example_sentence="Old example",
            created_at=datetime(2024, 8, 1, 12, 0, 0),
        )
        session.add(concept)
        session.flush()
        session.add(Lemma(concept_id=concept.id, language_code="en", entry_kind="word"))
        session.commit()
        concept_id = concept.id

    batch_calls: list[dict] = []

    def _fake_batch(**kwargs):
        batch_calls.append(kwargs)
        return None

    monkeypatch.setattr(
        "app.services.admin_concept_service.run_batch_lemma_generation_sync",
        lambda **kwargs: batch_calls.append(kwargs),
    )

    response = client.patch(
        f"/api/v1/admin/concepts/{concept_id}",
        json={
            "term": "Updated term",
            "description": "New desc",
            "example_sentence": "Old example",
            "cefr": "A1",
            "word_type": "noun",
            "attribution": None,
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["term"] == "Updated term"
    assert data["lemmas_regenerated"] is True
    assert data["languages_regenerated"] == 1
    assert len(batch_calls) == 1
    assert batch_calls[0]["concept_id"] == concept_id
    assert batch_calls[0]["target_language_codes"] == ["en"]

    response2 = client.patch(
        f"/api/v1/admin/concepts/{concept_id}",
        json={
            "term": "Updated term",
            "description": "New desc",
            "example_sentence": "Old example",
            "cefr": "A2",
            "word_type": "noun",
            "attribution": None,
        },
        headers=headers,
    )
    assert response2.status_code == 200
    assert response2.json()["lemmas_regenerated"] is False


def test_admin_update_concept_metadata_only_skips_lemma_regen(client: TestClient, monkeypatch):
    """Topics, CEFR, word type, and attribution must not trigger lemma regeneration."""
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()
        headers = admin_headers(session, id=1)
        topic_a = Topic(name="Meta topic A", icon="🍎")
        topic_b = Topic(name="Meta topic B", icon="📘")
        session.add(topic_a)
        session.add(topic_b)
        session.flush()
        concept = Concept(
            user_id=1,
            term="Stable term",
            description="lowercase description",
            example_sentence="Same example",
            cefr="A1",
            word_type="noun",
            attribution="Old credit",
            created_at=datetime(2024, 8, 1, 12, 0, 0),
        )
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic_a.id))
        session.add(Lemma(concept_id=concept.id, language_code="en", entry_kind="word"))
        session.commit()
        concept_id = concept.id
        topic_b_id = topic_b.id

    batch_calls: list[dict] = []
    monkeypatch.setattr(
        "app.services.admin_concept_service.run_batch_lemma_generation_sync",
        lambda **kwargs: batch_calls.append(kwargs),
    )

    response = client.patch(
        f"/api/v1/admin/concepts/{concept_id}",
        json={
            "term": "Stable term",
            "description": "lowercase description",
            "example_sentence": "Same example",
            "cefr": "B1",
            "word_type": "verb",
            "attribution": "New credit",
            "topic_ids": [topic_b_id],
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["cefr"] == "B1"
    assert data["word_type"] == "verb"
    assert data["attribution"] == "New credit"
    assert [t["id"] for t in data["topics"]] == [topic_b_id]
    assert data["lemmas_regenerated"] is False
    assert data["languages_regenerated"] == 0
    assert batch_calls == []


def test_admin_regenerate_concept_image(client: TestClient, monkeypatch):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        concept = Concept(user_id=1, term="Picture me", description="A test card")
        session.add(concept)
        session.commit()
        concept_id = concept.id

    monkeypatch.setattr(
        "app.services.admin_concept_service.generate_concept_image_logic",
        lambda session, request: None,
    )
    monkeypatch.setattr(
        "app.services.admin_concept_service.get_concept_image_url",
        lambda cid, **_: f"/assets/{cid}.jpg",
    )

    response = client.post(
        f"/api/v1/admin/concepts/{concept_id}/regenerate-image",
        headers=headers,
    )
    assert response.status_code == 200
    assert response.json()["image_url"] == f"/assets/{concept_id}.jpg"


def test_resolve_concept_ids_matches_list_total(client: TestClient, monkeypatch):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        concept_no_image = Concept(
            user_id=1,
            term="Resolver alpha",
            cefr="A1",
            created_at=datetime(2024, 12, 1, 12, 0, 0),
        )
        concept_with_image = Concept(
            user_id=1,
            term="Resolver beta",
            cefr="A1",
            created_at=datetime(2024, 12, 2, 12, 0, 0),
        )
        session.add(concept_no_image)
        session.add(concept_with_image)
        session.commit()
        with_image_id = concept_with_image.id
        no_image_id = concept_no_image.id

    monkeypatch.setattr(
        "app.services.admin_concept_service.get_concept_ids_with_images",
        lambda: {with_image_id},
    )

    with Session(engine) as session:
        ids = resolve_concept_ids_for_admin_filters(
            session,
            from_s="2024-12-01",
            to_s="2024-12-31",
            entry_kinds=None,
            cefr_levels=["A1"],
            word_types=None,
            language_codes=None,
            user_id=None,
            term_contains=None,
            description_contains=None,
            topic_ids=None,
            has_image=[0],
            topic_visibility=None,
        )

    response = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-12-01",
            "to": "2024-12-31",
            "cefr": "A1",
            "has_image": 0,
        },
        headers=headers,
    )
    assert response.status_code == 200
    assert response.json()["total"] == len(ids)
    assert ids == {no_image_id}


def test_resolve_concept_ids_has_image_zero_uses_per_concept_disk_check(
    client: TestClient, monkeypatch
):
    with Session(engine) as session:
        admin_headers(session, id=1)
        concept_no_image = Concept(
            user_id=1,
            term="Disk no image",
            cefr="A1",
            created_at=datetime(2024, 12, 3, 12, 0, 0),
        )
        concept_with_image = Concept(
            user_id=1,
            term="Disk has image",
            cefr="A1",
            created_at=datetime(2024, 12, 4, 12, 0, 0),
        )
        session.add(concept_no_image)
        session.add(concept_with_image)
        session.commit()
        with_image_id = concept_with_image.id
        no_image_id = concept_no_image.id

    # Glob snapshot misses the image, but per-concept path check finds it.
    monkeypatch.setattr(
        "app.services.admin_concept_service.get_concept_ids_with_images",
        lambda: set(),
    )

    def _has_image(concept_id: int) -> bool:
        return concept_id == with_image_id

    monkeypatch.setattr(
        "app.services.admin_concept_service.concept_has_on_disk_image",
        _has_image,
    )

    with Session(engine) as session:
        ids = resolve_concept_ids_for_admin_filters(
            session,
            from_s="2024-12-01",
            to_s="2024-12-31",
            entry_kinds=None,
            cefr_levels=["A1"],
            word_types=None,
            language_codes=None,
            user_id=None,
            term_contains=None,
            description_contains=None,
            topic_ids=None,
            has_image=[0],
            topic_visibility=None,
        )

    assert ids == {no_image_id}


def test_admin_concepts_dimensions(client: TestClient):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        session.add(Concept(user_id=1, term="Dim test", cefr="A2", word_type="adj"))
        session.commit()

    response = client.get("/api/v1/admin/concepts/dimensions", headers=headers)
    assert response.status_code == 200
    data = response.json()
    assert "A2" in data["cefr_levels"]
    assert "adj" in data["word_types"]
    assert data["entry_kinds"] == ["word", "phrase", "sentence"]


def test_admin_concepts_list_filters_by_lemma_model(client: TestClient):
    from app.models.models import LemmaVersion

    with Session(engine) as session:
        ensure_lang(session, "en", "English (British)")
        ensure_lang(session, "lt", "Lithuanian")
        headers = admin_headers(session, id=1)
        made = {}
        for term, models in (("both", ["new", "old"]), ("old only", ["old"]), ("new only", ["new"])):
            concept = Concept(user_id=1, term=term, created_at=datetime(2024, 6, 1, 12, 0, 0))
            session.add(concept)
            session.flush()
            lemma = Lemma(concept_id=concept.id, language_code="lt", entry_kind="word")
            session.add(lemma)
            session.flush()
            for model in models:
                session.add(LemmaVersion(lemma_id=lemma.id, model=model, content="{}"))
            made[term] = concept.id
        session.commit()

    def terms(*models: str, language: str | None = None) -> set[str]:
        params = [("from", "2024-06-01"), ("to", "2024-06-30"), *(("lemma_model", m) for m in models)]
        if language:
            params.append(("language", language))
        r = client.get("/api/v1/admin/concepts", params=params, headers=headers)
        assert r.status_code == 200, r.text
        return {item["term"] for item in r.json()["items"]}

    assert terms("has:new") == {"both", "new only"}
    assert terms("has:new", "has:old") == {"both"}
    assert terms("has:old", "lacks:new") == {"old only"}
    assert terms("has:new", language="lt") == {"both", "new only"}
    assert terms("has:new", language="en") == set()  # the version must be on a lemma in that language
    assert terms() == {"both", "old only", "new only"}
