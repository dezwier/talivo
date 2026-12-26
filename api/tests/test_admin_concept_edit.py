"""Admin concept edits (the Cards tab's edit dialog and image button)."""
from datetime import datetime

from factories import admin_headers
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.language import Language
from app.models.models import Concept, Lemma, Topic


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



def test_admin_edit_keeps_a_cards_place_in_its_pack(client: TestClient):
    with Session(engine) as session:
        headers = admin_headers(session, id=1)
        pack = Topic(name="A1.1 Vocab")
        session.add(pack)
        session.flush()
        concept = Concept(user_id=1, term="window", cefr="A1")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=pack.id, position=7, group_name="home"))
        session.commit()
        concept_id, pack_id = concept.id, pack.id

    response = client.patch(
        f"/api/v1/admin/concepts/{concept_id}",
        json={
            "term": "window", "description": "an opening in a wall", "example_sentence": None,
            "cefr": "A1", "word_type": None, "attribution": None, "topic_ids": [pack_id],
        },
        headers=headers,
    )
    assert response.status_code == 200

    with Session(engine) as session:
        link = session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)).one()
        assert (link.position, link.group_name) == (7, "home")


def test_admin_can_edit_public_topics_only():
    """An admin may put cards in any public topic, owner or not; a private one stays its owner's."""
    from factories import make_admin, make_user

    from app.models.enums import TopicVisibility
    from app.services.concept_service import user_can_edit_topic

    with Session(engine) as session:
        admin, _ = make_admin(session)
        user = make_user(session)
        public = Topic(name="Public deck", icon="🌍", visibility=TopicVisibility.PUBLIC)
        private = Topic(name="Private deck", icon="🔒", visibility=TopicVisibility.PRIVATE)
        session.add(public)
        session.add(private)
        session.commit()

        assert user_can_edit_topic(session, public.id, admin.id)
        assert not user_can_edit_topic(session, private.id, admin.id)
        assert not user_can_edit_topic(session, public.id, user.id)
