"""Grammar breakdown must not leak private lemma text to unrelated users."""
import json
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.security import create_access_token
from app.models.enums import TopicVisibility
from app.models.models import (
    Concept,
    ConceptTopic,
    GrammarBreakdown,
    Language,
    Lemma,
    Topic,
    UserTopic,
)
from conftest import _create_user, engine


def _seed_private_phrase_with_breakdown(session: Session, suffix: str):
    owner = _create_user(session, f"gb_owner_{suffix}", f"gb_owner_{suffix}@example.com")
    outsider = _create_user(session, f"gb_out_{suffix}", f"gb_out_{suffix}@example.com")
    if session.get(Language, "nl") is None:
        session.add(Language(code="nl", name="Dutch"))
    topic = Topic(name=f"Private GB {suffix}", visibility=TopicVisibility.PRIVATE)
    session.add(topic)
    session.flush()
    session.add(
        UserTopic(
            user_id=owner.id,
            topic_id=topic.id,
            owner=True,
            liked=False,
            subscribed=False,
            shared=False,
        )
    )
    concept = Concept(user_id=owner.id, term=f"secret-{suffix}")
    session.add(concept)
    session.flush()
    session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
    lemma = Lemma(concept_id=concept.id, language_code="nl", entry_kind="phrase")
    session.add(lemma)
    session.flush()
    session.add(
        GrammarBreakdown(
            lemma_id=lemma.id,
            explanation_language_code="en",
            explanation=json.dumps(
                [
                    {
                        "word_group": f"geheime zin {suffix}",
                        "explanation": "A private phrase explanation.",
                    }
                ],
                ensure_ascii=False,
            ),
        )
    )
    session.commit()
    return {
        "owner_id": owner.id,
        "outsider_id": outsider.id,
        "lemma_id": lemma.id,
        "secret": f"geheime zin {suffix}",
    }


def test_grammar_breakdown_private_lemma_hidden_from_outsider(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        seeded = _seed_private_phrase_with_breakdown(session, suffix)

    outsider_headers = {
        "Authorization": (
            f"Bearer {create_access_token(data={'sub': str(seeded['outsider_id'])})}"
        )
    }
    response = client.get(
        f"/api/v1/grammar-breakdown/{seeded['lemma_id']}",
        headers=outsider_headers,
        params={"explanation_language": "en"},
    )
    assert response.status_code == 404
    assert seeded["secret"] not in response.text

    exists = client.get(
        f"/api/v1/grammar-breakdown/{seeded['lemma_id']}/exists",
        headers=outsider_headers,
        params={"explanation_language": "en"},
    )
    assert exists.status_code == 404


def test_grammar_breakdown_owner_can_read_private_lemma(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        seeded = _seed_private_phrase_with_breakdown(session, suffix)

    owner_headers = {
        "Authorization": (
            f"Bearer {create_access_token(data={'sub': str(seeded['owner_id'])})}"
        )
    }
    response = client.get(
        f"/api/v1/grammar-breakdown/{seeded['lemma_id']}",
        headers=owner_headers,
        params={"explanation_language": "en"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["breakdown"][0]["word_group"] == seeded["secret"]
