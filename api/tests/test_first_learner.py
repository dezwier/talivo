"""GET /users/me/first-learner: the user's languages and pair nobody else has yet."""

from factories import bearer, ensure_lang, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Concept, ConceptTopic, Lemma, Topic


def _lemma_in(user, *codes: str) -> None:
    """Each language has a lemma: the nightly jobs came by."""
    with Session(engine) as session:
        for code in codes:
            ensure_lang(session, code)
            concept = Concept(user_id=user.id, term=f"term-{code}")
            session.add(concept)
            session.flush()
            session.add(Lemma(concept_id=concept.id, language_code=code, status="active", source="test"))
        session.commit()


def _starter_pack(user, code: str, *, cards: int, made: int) -> None:
    """A1.1 Vocab with this many cards, the first `made` of them with a lemma in the language."""
    with Session(engine) as session:
        ensure_lang(session, code)
        topic = Topic(name="A1.1 Vocab", visibility="public", word_type="words")
        session.add(topic)
        session.flush()
        for n in range(cards):
            concept = Concept(user_id=user.id, term=f"starter-{n}")
            session.add(concept)
            session.flush()
            session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
            if n < made:
                session.add(Lemma(concept_id=concept.id, language_code=code, status="active", source="test"))
        session.commit()


def _get(client: TestClient, user) -> dict:
    response = client.get("/api/v1/users/me/first-learner", headers=bearer(user))
    assert response.status_code == 200
    return response.json()


def test_alone_with_both_languages_and_the_pair(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="sa")
    assert _get(client, me) == {"languages": ["eu", "sa"], "pair": True}


def test_a_language_someone_else_has_in_either_role_is_not_first(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="sa")
    make_user(lang_native="sa", lang_learning="en")
    _lemma_in(me, "sa")
    assert _get(client, me) == {"languages": ["eu"], "pair": True}


def test_a_language_without_lemmas_counts_even_when_someone_else_has_it(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="sa")
    make_user(lang_native="sa", lang_learning="eu")
    _lemma_in(me, "eu")
    assert _get(client, me) == {"languages": ["sa"], "pair": True}


def test_alone_with_a_language_whose_starter_pack_is_made_is_not_told(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="ee")
    _starter_pack(me, "ee", cards=10, made=9)
    assert _get(client, me) == {"languages": ["eu"], "pair": True}


def test_alone_with_a_language_whose_starter_pack_is_half_made_is_told(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="ee")
    _starter_pack(me, "ee", cards=10, made=5)
    assert _get(client, me) == {"languages": ["eu", "ee"], "pair": True}


def test_the_same_pair_elsewhere_is_not_first(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="sa")
    make_user(lang_native="EU", lang_learning="sa")
    _lemma_in(me, "eu", "sa")
    assert _get(client, me) == {"languages": [], "pair": False}


def test_no_learning_language_no_pair(client: TestClient):
    me = make_user(lang_native="eu", lang_learning="")
    assert _get(client, me) == {"languages": ["eu"], "pair": False}


def test_needs_sign_in(client: TestClient):
    assert client.get("/api/v1/users/me/first-learner").status_code in (401, 403)
