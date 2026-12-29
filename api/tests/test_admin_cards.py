"""The admin's Cards tab: stats, candidates and rows of the three levels under one filter set."""
from dataclasses import replace
from types import SimpleNamespace

import pytest
from factories import ensure_lang, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.models.models import (
    Concept,
    ConceptImage,
    ConceptTopic,
    GrammarBreakdown,
    Language,
    Lemma,
    LemmaVersion,
    Topic,
    UserTopic,
)
from app.services.admin_cards.candidates import (
    breakdown_candidates,
    image_candidates,
    lemma_candidates,
)
from app.services.admin_cards.filters import CardsFilter
from app.services.ai_model_service import LEGACY_MODEL, current_model

BASE = "/api/v1/admin/cards"
SCOPE = {"language": ["nl", "fr"], "native": ["en", "nl"]}


def _follower(session: Session, native: str, learning: str, *topic_ids: int, count: int = 1) -> None:
    """Users with this pair who follow these topics."""
    for _ in range(count):
        user = make_user(session, lang_native=native, lang_learning=learning)
        session.add_all([UserTopic(user_id=user.id, topic_id=t, subscribed=True) for t in topic_ids])
    session.commit()


@pytest.fixture
def world(client: TestClient, admin_user) -> SimpleNamespace:
    """On topic "A1.1 Vocab": house (the admin's) and cat (a learner's); dog has no topic.

    house: current image; nl lemma of the current model (en breakdown current), fr lemma of an
    older model (en breakdown older). cat: older image (a learner's: never redone); nl typed by hand.
    Both have an en lemma too: only a card with a lemma in both languages gets a breakdown.
    """
    admin, headers = admin_user
    text, image = current_model("text"), current_model("image")
    with Session(engine) as session:
        for code in ("en", "nl", "fr"):
            ensure_lang(session, code)
        learner = make_user(session)
        topic = Topic(name="A1.1 Vocab", visibility="public", word_type="words")
        session.add(topic)
        session.flush()
        # Users with these pairs, who follow the topic: only languages and pairs some user has,
        # on topics they have, are generated.
        for native, learning in (("en", "nl"), ("en", "fr"), ("nl", "fr")):
            _follower(session, native, learning, topic.id)
        house = Concept(user_id=admin.id, term="house", cefr="A1", word_type="noun")
        cat = Concept(user_id=learner.id, term="cat", cefr="A1", word_type="noun")
        dog = Concept(user_id=admin.id, term="dog", cefr="A2", word_type="noun")
        session.add_all([topic, house, cat, dog])
        session.flush()
        session.add_all([ConceptTopic(concept_id=house.id, topic_id=topic.id, position=2),
                         ConceptTopic(concept_id=cat.id, topic_id=topic.id, position=1)])
        house_nl = Lemma(concept_id=house.id, language_code="nl", entry_kind="word")
        house_fr = Lemma(concept_id=house.id, language_code="fr", entry_kind="word")
        cat_nl = Lemma(concept_id=cat.id, language_code="nl", entry_kind="word")
        session.add_all([house_nl, house_fr, cat_nl])
        session.add_all([Lemma(concept_id=c.id, language_code="en", entry_kind="word") for c in (house, cat)])
        session.flush()
        session.add_all([
            LemmaVersion(lemma_id=house_nl.id, model=text, content="{}"),
            LemmaVersion(lemma_id=house_fr.id, model=LEGACY_MODEL, content="{}"),
            GrammarBreakdown(lemma_id=house_nl.id, explanation_language_code="en", explanation="[]", model=text),
            GrammarBreakdown(lemma_id=house_fr.id, explanation_language_code="en", explanation="[]", model=LEGACY_MODEL),
            ConceptImage(concept_id=house.id, model=image, asset_path="/assets/h.webp", mtime=1),
            ConceptImage(concept_id=cat.id, model=LEGACY_MODEL, asset_path="/assets/c.webp", mtime=1),
        ])
        session.commit()
        return SimpleNamespace(
            headers=headers, topic=topic.id, house=house.id, cat=cat.id, dog=dog.id,
            house_nl=house_nl.id, house_fr=house_fr.id, cat_nl=cat_nl.id,
        )


def _get(client: TestClient, world, path: str, **params):
    response = client.get(f"{BASE}{path}", params={"topic_id": [world.topic], **SCOPE, **params}, headers=world.headers)
    assert response.status_code == 200, response.text
    return response.json()


def test_the_cards_tab_is_admin_only(client: TestClient, auth_headers: dict):
    assert client.get(f"{BASE}/concepts/stats", headers=auth_headers).status_code == 403


def test_dimensions_list_topics_in_level_order_with_counts(client: TestClient, world):
    body = client.get(f"{BASE}/dimensions", headers=world.headers).json()
    topic = next(t for t in body["topics"] if t["id"] == world.topic)
    assert topic == {"id": world.topic, "name": "A1.1 Vocab", "icon": None, "visibility": "public", "count": 2}
    assert body["cefr_levels"] == ["A1", "A2"] and body["text_model"] == current_model("text")


def test_concept_level(client: TestClient, world):
    stats = _get(client, world, "/concepts/stats")
    assert stats["total"] == 2
    assert stats["image"] == {"current": 1, "older": 1, "none": 0}
    # cat is a learner's: its image is never redone; house has the current model's.
    assert stats["candidates"] == 0
    assert stats["by_topic"] == [{"key": "A1.1 Vocab", "current": 1, "older": 1}]
    rows = _get(client, world, "/concepts/rows", sort_by="term")
    assert rows["total"] == 2
    assert [(r["term"], r["image_state"], r["lemma_languages"]) for r in rows["items"]] == [
        ("cat", "older", ["en", "nl"]), ("house", "current", ["en", "fr", "nl"]),
    ]
    by_pack = _get(client, world, "/concepts/rows", sort_by="pack")
    assert [(r["term"], r["pack_position"]) for r in by_pack["items"]] == [("cat", 1), ("house", 2)]
    by_lemmas = _get(client, world, "/concepts/rows", sort_by="lemma_count", sort_dir="desc")
    assert [(r["term"], r["lemma_count"]) for r in by_lemmas["items"]] == [("house", 3), ("cat", 2)]


def test_the_image_model_filter_narrows_the_concept_level(client: TestClient, world):
    # house has the newest image model's image; cat only the legacy model's.
    legacy = _get(client, world, "/concepts/stats", image_model=LEGACY_MODEL)
    assert (legacy["total"], legacy["image"]) == (1, {"current": 0, "older": 1, "none": 0})
    assert [r["term"] for r in _get(client, world, "/concepts/rows", image_model=LEGACY_MODEL)["items"]] == ["cat"]
    newest = _get(client, world, "/concepts/stats", image_model=current_model("image"))
    assert (newest["total"], newest["image"]["current"], newest["candidates"]) == (1, 1, 0)
    missing = _get(client, world, "/concepts/stats", image_model="missing")
    assert (missing["total"], missing["candidates"]) == (0, 0)
    # The text model filter leaves the concept level alone.
    assert _get(client, world, "/concepts/stats", model="missing")["total"] == 2


def test_lemma_level(client: TestClient, world):
    stats = _get(client, world, "/lemmas/stats")
    assert stats["states"] == {"current": 1, "older": 1, "human": 1, "missing": 1}
    assert stats["total"] == 3  # the lemmas that exist: the missing one apart
    assert stats["candidates"] == 2
    assert {row["key"]: (row["current"], row["older"], row["human"], row["missing"]) for row in stats["by_language"]} == {
        "nl": (1, 0, 1, 0), "fr": (0, 1, 0, 1),
    }
    rows = _get(client, world, "/lemmas/rows")
    assert rows["total"] == 3
    assert {r["id"]: r["state"] for r in rows["items"]} == {
        world.house_nl: "current", world.house_fr: "older", world.cat_nl: "human",
    }


def test_the_model_filter_narrows_the_counts_to_that_models_work(client: TestClient, world):
    # house_fr is the legacy model's only; house_nl the newest's; cat_nl typed by hand; cat fr missing.
    lemmas = _get(client, world, "/lemmas/stats", model=LEGACY_MODEL)
    assert lemmas["text_model"] == current_model("text")
    assert lemmas["states"] == {"current": 0, "older": 1, "human": 0, "missing": 0}
    assert lemmas["by_model"] == [{"key": LEGACY_MODEL, "count": 1}]
    assert [r["id"] for r in _get(client, world, "/lemmas/rows", model=LEGACY_MODEL)["items"]] == [world.house_fr]
    cards = _get(client, world, "/cards/stats", model=LEGACY_MODEL)
    assert cards["states"] == {"current": 0, "older": 1, "missing": 0}
    made = _get(client, world, "/cards/rows", model=LEGACY_MODEL)
    assert [(r["lemma_id"], r["native"]) for r in made["items"]] == [(world.house_fr, "en")]

    newest = _get(client, world, "/lemmas/stats", model=current_model("text"))
    assert newest["states"] == {"current": 1, "older": 0, "human": 0, "missing": 0}
    assert newest["candidates"] == 0

    lemmas = _get(client, world, "/lemmas/stats", model="missing")
    assert lemmas["states"] == {"current": 0, "older": 0, "human": 0, "missing": 1}
    assert lemmas["by_model"] == []
    assert _get(client, world, "/lemmas/rows", model="missing")["total"] == 0
    cards = _get(client, world, "/cards/stats", model="missing")
    assert cards["states"] == {"current": 0, "older": 0, "missing": 2}
    assert _get(client, world, "/cards/rows", model="missing")["total"] == 2


def test_the_model_filter_picks_what_the_newest_model_makes(client: TestClient, world):
    def scoped(model):
        return CardsFilter.build(topic_ids=[world.topic], languages=["nl", "fr"], natives=["en", "nl"], model=model)

    with Session(engine) as session:
        assert lemma_candidates(session, scoped(LEGACY_MODEL)) == [(world.house, "fr")]
        # house_fr's text is only the legacy model's: notes made now would not be shown with it.
        assert breakdown_candidates(session, scoped(LEGACY_MODEL)) == []
        assert lemma_candidates(session, scoped("missing")) == [(world.cat, "fr")]
        assert set(breakdown_candidates(session, scoped("missing"))) == {(world.cat_nl, "nl", "en")}
        assert breakdown_candidates(session, scoped(current_model("text"))) == []
    lemmas = _get(client, world, "/lemmas/stats", model=LEGACY_MODEL)
    assert lemmas["candidates"] == 1
    assert {r["key"]: r["to_make"] for r in lemmas["by_language"]} == {"fr": 1}
    cards = _get(client, world, "/cards/stats", model=LEGACY_MODEL)
    assert cards["candidates"] == 0
    assert {(p["language"], p["native"]): p["to_make"] for p in cards["pairs"]}[("fr", "en")] == 0
    assert _get(client, world, "/cards/stats", model="missing")["candidates"] == 1


def test_user_languages_keep_the_languages_users_speak_or_learn(client: TestClient, world, monkeypatch):
    from app.services.admin_cards import filters

    with Session(engine) as session:
        make_user(session, lang_native="fr", lang_learning="nl")
        assert {"fr", "nl"} <= filters.user_language_codes(session)
    monkeypatch.setattr(filters, "user_language_codes", lambda session: {"nl", "en"})
    stats = _get(client, world, "/lemmas/stats", user_languages=True)
    assert [row["key"] for row in stats["by_language"]] == ["nl"]
    cards = _get(client, world, "/cards/stats", user_languages=True)
    assert {(p["language"], p["native"]) for p in cards["pairs"]} == {("nl", "en")}


def test_language_and_pair_rows_count_their_users(client: TestClient, world, monkeypatch):
    from app.services.admin_cards import levels

    monkeypatch.setattr(levels, "users_by_pair", lambda session, topic_ids=None: {("en", "nl"): 3, ("en", "fr"): 1})
    monkeypatch.setattr(levels, "users_by_language", lambda session, topic_ids=None: {
        "en": {"native": 4, "learning": 0}, "nl": {"native": 0, "learning": 3}, "fr": {"native": 0, "learning": 1},
    })
    lemmas = _get(client, world, "/lemmas/stats")
    assert {r["key"]: (r["users_native"], r["users_learning"]) for r in lemmas["by_language"]} == {
        "nl": (0, 3), "fr": (0, 1),
    }
    cards = _get(client, world, "/cards/stats")
    assert {(p["native"], p["language"]): p["users"] for p in cards["pairs"]} == {
        ("en", "nl"): 3, ("en", "fr"): 1, ("nl", "fr"): 0,
    }


def test_rows_without_users_keep_their_button_unless_only_languages_with_users(client: TestClient, world, monkeypatch):
    """With "only languages with users" off, a language or pair no user has can still be generated."""
    from app.services.admin_cards import levels

    monkeypatch.setattr(levels, "users_by_language", lambda session, topic_ids=None: {"nl": {"native": 0, "learning": 3}})
    monkeypatch.setattr(levels, "users_by_pair", lambda session, topic_ids=None: {})
    lemmas = _get(client, world, "/lemmas/stats")
    assert {r["key"]: r["to_make"] for r in lemmas["by_language"]}["fr"] > 0
    assert lemmas["candidates"] == sum(r["to_make"] for r in lemmas["by_language"])
    cards = _get(client, world, "/cards/stats")
    assert cards["candidates"] == sum(p["to_make"] for p in cards["pairs"]) == 1  # cat_nl en

    # With it on, the counts are already only what users have on their topics: a row's button
    # says what the work list holds, whatever the row's users bar shows.
    with_users = _get(client, world, "/lemmas/stats", user_languages=True)
    assert with_users["candidates"] == sum(r["to_make"] for r in with_users["by_language"]) > 0
    scoped = _get(client, world, "/cards/stats", user_languages=True)
    assert scoped["candidates"] == sum(p["to_make"] for p in scoped["pairs"])


def test_row_users_are_the_users_of_the_language_who_have_the_topic(client: TestClient, world):
    with Session(engine) as session:
        second = Topic(name="A1.2 Vocab", visibility="public", word_type="words")
        tree = Concept(user_id=None, term="tree", cefr="A1", word_type="noun")
        session.add_all([second, tree])
        session.flush()
        tree_nl = Lemma(concept_id=tree.id, language_code="nl", entry_kind="word")
        tree_en = Lemma(concept_id=tree.id, language_code="en", entry_kind="word")
        session.add_all([ConceptTopic(concept_id=tree.id, topic_id=second.id, position=1), tree_nl, tree_en])
        session.flush()
        session.add(LemmaVersion(lemma_id=tree_nl.id, model=LEGACY_MODEL, content="{}"))  # to make again
        session.commit()
        _follower(session, "en", "nl", second.id, count=3)
        _follower(session, "en", "nl", count=4)  # follow no topic: on no row
        topics = [world.topic, second.id]
    lemmas = _get(client, world, "/lemmas/stats", topic_id=topics)
    rows = {(r["topic"], r["key"]): (r["users_native"], r["users_learning"]) for r in lemmas["by_language_topic"]}
    assert rows[("A1.1 Vocab", "nl")] == (1, 1) and rows[("A1.2 Vocab", "nl")] == (0, 3)
    assert rows[("A1.1 Vocab", "fr")] == (0, 2) and rows[("A1.2 Vocab", "fr")] == (0, 0)
    # A1.2 Dutch has the most users on its topic: its row comes first, before every A1.1 row.
    first = lemmas["by_language_topic"][0]
    assert (first["topic"], first["key"]) == ("A1.2 Vocab", "nl")
    assert {r["key"]: r["users_learning"] for r in lemmas["by_language"]}["nl"] == 4  # either topic
    cards = _get(client, world, "/cards/stats", topic_id=topics)
    pairs = {(p["topic"], p["native"], p["language"]): p["users"] for p in cards["topic_pairs"]}
    assert pairs[("A1.1 Vocab", "en", "nl")] == 1 and pairs[("A1.2 Vocab", "en", "nl")] == 3


def test_the_author_of_a_public_pack_is_not_its_user_unless_they_follow_it(client: TestClient, world):
    """Owning a public pack is not having it; owning a private topic is."""
    from app.services.admin_cards.filters import users_by_pair

    with Session(engine) as session:
        private = Topic(name="Mine", visibility="private", word_type="words")
        session.add(private)
        session.flush()
        author = make_user(session, lang_native="sv", lang_learning="nl")
        session.add_all([
            UserTopic(user_id=author.id, topic_id=world.topic, owner=True),
            UserTopic(user_id=author.id, topic_id=private.id, owner=True),
        ])
        session.commit()
        public_id, private_id, author_id = world.topic, private.id, author.id
        assert users_by_pair(session, (public_id,)).get(("sv", "nl"), 0) == 0
        assert users_by_pair(session, (private_id,))[("sv", "nl")] == 1
        link = session.get(UserTopic, (author_id, public_id))
        link.subscribed = True
        session.commit()
        assert users_by_pair(session, (public_id,))[("sv", "nl")] == 1


def test_a_concept_on_two_topics_counts_for_a_pack_only_by_that_packs_users(client: TestClient, world):
    """house is also on a second pack nobody Dutch or French follows: with "only languages and
    topics with users" that pack has no rows, though the same users follow house's other topic."""
    with Session(engine) as session:
        second = Topic(name="A1.3 Vocab", visibility="public", word_type="words")
        session.add(second)
        session.flush()
        session.add(ConceptTopic(concept_id=world.house, topic_id=second.id, position=1))
        session.commit()
        _follower(session, "de", "it", second.id)
        topics = [world.topic, second.id]
        scoped = CardsFilter.build(topic_ids=[second.id], user_languages=True)
        assert lemma_candidates(session, scoped) == []
    lemmas = _get(client, world, "/lemmas/stats", topic_id=topics, user_languages=True)
    assert {r["topic"] for r in lemmas["by_language_topic"]} == {"A1.1 Vocab"}
    cards = _get(client, world, "/cards/stats", topic_id=topics, user_languages=True)
    assert {p["topic"] for p in cards["topic_pairs"] if p["total"]} == {"A1.1 Vocab"}


def test_users_by_pair_and_language_count_users(client: TestClient):
    from app.services.admin_cards.filters import users_by_language, users_by_pair

    with Session(engine) as session:
        before = users_by_pair(session).get(("zz", "yy"), 0)
        make_user(session, lang_native="zz", lang_learning="yy")
        make_user(session, lang_native="ZZ", lang_learning="yy")
        assert users_by_pair(session)[("zz", "yy")] == before + 2
        assert users_by_language(session)["yy"]["learning"] >= 2


def test_card_level(client: TestClient, world):
    stats = _get(client, world, "/cards/stats")
    # house_nl: en; house_fr: en, nl; cat_nl: en (a lemma is never explained in its own language)
    assert stats["states"] == {"current": 1, "older": 1, "missing": 2}
    assert stats["candidates"] == 1  # cat_nl en; house_fr waits for the newest model's text
    assert sum(p["to_make"] for p in stats["pairs"]) == 1
    missing = _get(client, world, "/cards/rows", state="missing")
    assert missing["total"] == 2
    assert {(r["lemma_id"], r["native"]) for r in missing["items"]} == {(world.house_fr, "nl"), (world.cat_nl, "en")}


def test_a_breakdown_needs_the_cards_lemma_in_both_languages(client: TestClient, world):
    """Without the lemma in the explanation language the card waits for its translation, and so do
    its notes: not counted, listed or made, with or without users; a pair without any has no row."""
    from app.crons.prefill_scope import scheduled_items

    with Session(engine) as session:
        for code in ("de", "hi"):
            ensure_lang(session, code)
        _follower(session, "de", "nl", world.topic)
        session.commit()
    scope = {"language": ["nl"], "native": ["de", "en", "hi"]}

    def counted() -> dict:
        stats = _get(client, world, "/cards/stats", **scope)
        assert {(p["language"], p["native"]) for p in stats["topic_pairs"]} == {
            (p["language"], p["native"]) for p in stats["pairs"]}
        assert stats["total"] == _get(client, world, "/cards/rows", **scope)["total"]
        with Session(engine) as session:
            f = CardsFilter.build(topic_ids=[world.topic], languages=scope["language"], natives=scope["native"])
            assert len(breakdown_candidates(session, f)) == stats["candidates"]
        return {p["native"]: (p["total"], p["to_make"]) for p in stats["pairs"]}

    # German has a user of the pair, Hindi none; neither has a lemma.
    assert counted() == {"en": (2, 1)}
    assert (world.house_nl, "nl", "de") not in scheduled_items("breakdown")

    with Session(engine) as session:
        session.add_all([
            Lemma(concept_id=world.house, language_code="de", entry_kind="word"),
            Lemma(concept_id=world.house, language_code="hi", entry_kind="word"),
            Lemma(concept_id=world.dog, language_code="hi", entry_kind="word"),  # not on the topic
        ])
        session.commit()
    # Only the card that has both, not all of the pack.
    assert counted() == {"en": (2, 1), "de": (1, 1), "hi": (1, 1)}
    made = scheduled_items("breakdown")
    assert (world.house_nl, "nl", "de") in made and (world.cat_nl, "nl", "de") not in made


def test_notes_without_the_explanation_languages_lemma_do_not_count(client: TestClient, world):
    with Session(engine) as session:
        ensure_lang(session, "de")
        session.add(GrammarBreakdown(
            lemma_id=world.house_nl, explanation_language_code="de", explanation="[]", model=current_model("text"),
        ))
        session.commit()
    stats = _get(client, world, "/cards/stats", language=["nl"], native=["de"])
    assert (stats["total"], stats["pairs"], stats["by_model"]) == (0, [], [])


def test_two_lemmas_of_a_concept_in_one_language_count_twice(client: TestClient, world):
    with Session(engine) as session:
        session.add(Lemma(concept_id=world.cat, language_code="nl", entry_kind="word"))
        session.commit()
    pair = _get(client, world, "/cards/stats", language=["nl"], native=["en"])["pairs"][0]
    assert (pair["total"], pair["to_make"]) == (3, 2)


def test_notes_on_another_models_text_do_not_count(client: TestClient, world):
    """The newest model's notes on house_fr (text only the legacy model wrote) are not shown in
    the app, so they count as missing, and nothing is made for it."""
    with Session(engine) as session:
        session.add(GrammarBreakdown(
            lemma_id=world.house_fr, explanation_language_code="nl", explanation="[]", model=current_model("text"),
        ))
        session.commit()
    stats = _get(client, world, "/cards/stats")
    assert stats["states"] == {"current": 1, "older": 1, "missing": 2}
    assert stats["candidates"] == 1


def test_candidate_lists_match_the_counts(client: TestClient, world):
    f = CardsFilter.build(topic_ids=[world.topic], languages=SCOPE["language"], natives=SCOPE["native"])
    with Session(engine) as session:
        assert image_candidates(session, f) == []
        assert set(lemma_candidates(session, f)) == {(world.house, "fr"), (world.cat, "fr")}
        assert set(breakdown_candidates(session, f)) == {(world.cat_nl, "nl", "en")}


def test_filters_narrow_every_level(client: TestClient, world):
    stats = _get(client, world, "/lemmas/stats", term="hou", entry_kind=["word"])
    # an entry kind filter only counts existing lemmas
    assert stats["states"] == {"current": 1, "older": 1, "human": 0, "missing": 0}
    assert client.get(f"{BASE}/lemmas/stats", params={"entry_kind": "verb"}, headers=world.headers).status_code == 400


def test_a_rerun_lemma_keeps_its_rows_unless_the_current_model_made_them_on_a_topic_card(client: TestClient, world):
    from app.crons.jobs.vocab_lemma_candidates import rerun_version_target

    with Session(engine) as session:
        # house is on a topic: nl made by the current model is updated in place
        assert rerun_version_target(session, world.house, "nl") is None
        # fr made by an older model: only the current model's version is made (again)
        assert rerun_version_target(session, world.house, "fr") == world.house_fr
        # dog has no topic: its lemma would be replaced by a new one, so the version is made instead
        lemma = Lemma(concept_id=world.dog, language_code="nl")
        session.add(lemma)
        session.flush()
        session.add(LemmaVersion(lemma_id=lemma.id, model=current_model("text"), content="{}"))
        session.commit()
        assert rerun_version_target(session, world.dog, "nl") == lemma.id


def test_a_rerun_breakdown_replaces_the_stored_one(client: TestClient, world):
    from sqlmodel import select

    from app.services.grammar_breakdown_service.service import store_breakdown

    items = [{"feature": "noun", "explanation": "a new one"}]
    with Session(engine) as session:
        store_breakdown(session, world.house_nl, "en", "word", items, current_model("text"), replace=True)
        session.commit()
        rows = session.exec(select(GrammarBreakdown).where(
            GrammarBreakdown.lemma_id == world.house_nl, GrammarBreakdown.explanation_language_code == "en",
        )).all()
    assert len(rows) == 1 and "a new one" in rows[0].explanation


def test_lemmas_come_public_topic_level_missing_then_older_and_users_first(client: TestClient, world, monkeypatch):
    """The order every generator uses (admin_cards.priority): what users have first, the
    language with more users on the topic first; then public topics, A1.1 before A1.2, missing
    before older."""
    with Session(engine) as session:
        a12 = Topic(name="A1.2 Vocab", visibility="public", word_type="words")
        kitchen = Topic(name="A1 Kitchen", visibility="private", word_type="words")
        tree = Concept(user_id=None, term="tree", cefr="A1", word_type="noun")
        lamp = Concept(user_id=None, term="lamp", cefr="A1", word_type="noun")
        session.add_all([a12, kitchen, tree, lamp])
        session.flush()
        session.add_all([ConceptTopic(concept_id=tree.id, topic_id=a12.id, position=1),
                         ConceptTopic(concept_id=lamp.id, topic_id=kitchen.id, position=1)])
        session.commit()
        f = CardsFilter.build(topic_ids=[world.topic, a12.id, kitchen.id], languages=["nl", "fr"])
        # With "only languages and topics with users", a language on a topic none of its users
        # has is left out; without it, all of that comes after everything users have. Five Dutch
        # users follow the two new topics, French ones (two) only A1.1 (the world's): the topic
        # with more users of its language goes first, whatever its level.
        _follower(session, "de", "nl", a12.id, kitchen.id, count=5)
        users_only = replace(f, user_languages=True)
        assert lemma_candidates(session, users_only) == [(tree.id, "nl"), (lamp.id, "nl"), (world.cat, "fr"), (world.house, "fr")]
        assert lemma_candidates(session, f) == [
            (tree.id, "nl"), (lamp.id, "nl"), (world.cat, "fr"), (world.house, "fr"), (tree.id, "fr"), (lamp.id, "fr"),
        ]
        _follower(session, "de", "fr", a12.id, kitchen.id, count=2)
        assert lemma_candidates(session, f) == [
            (tree.id, "nl"), (lamp.id, "nl"),  # five users on their topics: public before private
            # French has two users on each topic: the tie goes by the work
            (world.cat, "fr"),  # A1.1, missing
            (world.house, "fr"),  # A1.1, an older model's
            (tree.id, "fr"),  # A1.2
            (lamp.id, "fr"),  # only on a private topic: last
        ]
        assert lemma_candidates(session, users_only) == lemma_candidates(session, f)


def test_tied_languages_take_turns(client: TestClient):
    """Languages with as many users share the work: one each, then the next each, missing
    first; a language with more users goes before all of them."""
    from app.services.admin_cards.priority import Candidate, ordered

    no_topic = 10**9
    items = [Candidate((lang, n), no_topic, missing=False, users=1, group=lang) for lang in ("ar", "bs", "cs") for n in (1, 2)]
    items += [Candidate(("cs", 0), no_topic, missing=True, users=1, group="cs")]
    items += [Candidate(("nl", n), no_topic, missing=False, users=5, group="nl") for n in (1, 2)]
    with Session(engine) as session:
        assert ordered(session, CardsFilter(), items) == [
            ("nl", 1), ("nl", 2),  # more users
            ("cs", 0),  # then missing first
            ("ar", 1), ("bs", 1), ("cs", 1), ("ar", 2), ("bs", 2), ("cs", 2),  # tied: in turns
        ]


def test_tied_languages_take_turns_with_more_speakers_first(client: TestClient):
    """Speakers are the last tiebreak: tied languages still take turns, and within each turn the
    language with more speakers goes first; more users still beats more speakers."""
    from app.services.admin_cards.priority import Candidate, ordered

    no_topic = 10**9
    speakers = {"ar": 330, "bs": 2, "cs": 11}
    items = [
        Candidate((lang, n), no_topic, missing=False, users=1, speakers=speakers[lang], group=lang)
        for lang in ("ar", "bs", "cs") for n in (1, 2)
    ]
    items += [Candidate(("is", 1), no_topic, missing=False, users=2, speakers=0, group="is")]
    with Session(engine) as session:
        assert ordered(session, CardsFilter(), items) == [
            ("is", 1),  # more users
            ("ar", 1), ("cs", 1), ("bs", 1), ("ar", 2), ("cs", 2), ("bs", 2),  # in turns, most speakers first
        ]


def test_language_rows_carry_their_speakers(client: TestClient, world):
    with Session(engine) as session:
        nl = session.get(Language, "nl")
        nl.speakers = 24_000_000
        session.add(nl)
        session.commit()
    stats = _get(client, world, "/lemmas/stats")
    assert {row["key"]: row["speakers"] for row in stats["by_language"]} == {"nl": 24_000_000, "fr": 0}


def test_more_users_go_first_then_missing_then_the_oldest_model(client: TestClient):
    from app.services.admin_cards.priority import Candidate, ordered

    no_topic = 10**9  # no such concept: every candidate on the same (no) topic
    items = [
        Candidate(("older-new", 1), no_topic, missing=False, model_rank=1, users=10, group="a"),
        Candidate(("older-old", 2), no_topic, missing=False, model_rank=3, users=10, group="b"),
        Candidate(("missing-few", 3), no_topic, missing=True, users=1, group="c"),
        Candidate(("missing-many", 4), no_topic, missing=True, users=10, group="d"),
    ]
    with Session(engine) as session:
        assert [i[0] for i in ordered(session, CardsFilter(), items)] == [
            "missing-many", "older-old", "older-new", "missing-few",
        ]


def test_languages_without_users_follow_with_more_speakers_first(client: TestClient):
    """After every language (pair) with users, those without: the most speakers first, one done
    before the next, in each missing before older."""
    from app.services.admin_cards.priority import Candidate, ordered

    no_topic = 10**9
    items = [
        Candidate(("few", 1), no_topic, missing=True, users=0, speakers=5, group="few"),
        Candidate(("older-many", 1), no_topic, missing=False, users=0, speakers=900, group="older-many"),
        Candidate(("many", 1), no_topic, missing=True, users=0, speakers=900, group="many"),
        Candidate(("many-big-native", 1), no_topic, missing=True, users=0, speakers=900, group="mb", learning_speakers=50),
        Candidate(("used", 1), no_topic, missing=False, users=1, speakers=1, group="used"),
    ]
    with Session(engine) as session:
        assert [i[0] for i in ordered(session, CardsFilter(), items)] == [
            "used", "many-big-native", "many", "older-many", "few",
        ]


def test_the_nightly_prefills_never_make_what_no_user_has(client: TestClient, world):
    """A scheduled run keeps to the languages on topics their users have, also when it runs out
    of work; the rest is made only from the admin, with "only with users" off."""
    from app.crons.prefill_scope import scheduled_filter, scheduled_items

    with Session(engine) as session:
        # dog is on a topic only a Dutch learner follows.
        own = Topic(name="A1.2 Vocab", visibility="public", word_type="words")
        session.add(own)
        session.flush()
        session.add(ConceptTopic(concept_id=world.dog, topic_id=own.id, position=1))
        _follower(session, "de", "nl", own.id)
        f = scheduled_filter(session, languages=["nl", "fr"])
        users = lemma_candidates(session, f)
        everything = lemma_candidates(session, replace(f, user_languages=False))
        topics = [world.topic, own.id]
    assert users and len(everything) > len(users)
    for max_items in (None, 1, len(everything)):
        assert scheduled_items("lemma", languages=["nl", "fr"], max_items=max_items) == users
    stats = _get(client, world, "/lemmas/stats", topic_id=topics)
    scoped = _get(client, world, "/lemmas/stats", topic_id=topics, user_languages=True)
    assert stats["candidates"] == len(everything) > scoped["candidates"] == len(users)


def test_breakdowns_without_users_stop_at_the_limit(client: TestClient, world):
    """The pairs no user has are listed level by level only as far as a run can use."""
    with Session(engine) as session:
        f = CardsFilter.build(topic_ids=[world.topic])
        everything = breakdown_candidates(session, f)
        assert everything
        for limit in range(len(everything) + 2):
            assert breakdown_candidates(session, f, limit) == everything[:limit]


def test_ancient_and_fictional_languages_explain_nothing_unless_picked(client: TestClient):
    from app.services.admin_cards.filters import native_languages

    with Session(engine) as session:
        ensure_lang(session, "en")
        latin = ensure_lang(session, "la", "Latin")
        latin.category = "ancient"
        session.commit()
        assert "la" not in native_languages(session, CardsFilter())
        assert "en" in native_languages(session, CardsFilter())
        assert native_languages(session, CardsFilter.build(natives=["la"])) == ["la"]


def test_the_nightly_prefills_list_what_the_generate_buttons_would(client: TestClient, world):
    from app.crons.prefill_scope import scheduled_filter, scheduled_items

    with Session(engine) as session:
        f = scheduled_filter(session, topics=["A1.1 Vocab"], languages=["nl", "fr"])
        assert (f.topic_ids, f.languages, f.user_languages) == ((world.topic,), ("fr", "nl"), True)
        assert scheduled_items("lemma", topics=["A1.1 Vocab"], languages=["nl", "fr"]) == lemma_candidates(session, f)
        with pytest.raises(ValueError):
            scheduled_filter(session, topics=["No Such Topic"])


def test_breakdown_writer_does_not_change_lemma_version(client, world, monkeypatch):
    from app.services.generation_models import using_model, writer
    from app.services.grammar_breakdown_service import batch, get_existing_breakdown

    note = {"feature": "Plural", "explanation": "huizen"}
    seen = []

    def fake_call(prompt, **kwargs):
        seen.append(writer(kwargs["feature"]))
        return {"items": [{"id": world.house_nl, "notes": [note]}]}, {"model_name": "gpt-6-luna"}

    monkeypatch.setattr(batch, "call_llm_json", fake_call)
    monkeypatch.setattr(batch, "breakdown_source", lambda *_: ("huis", "house", None))
    with using_model("vocab_breakdown", "gpt-6-luna"):
        done, _ = batch.generate_breakdowns_batched([(world.house_nl, "en")], overwrite=True)
    assert done == {(world.house_nl, "en")} and seen == ["gpt-6-luna"]
    with Session(engine) as session:
        from sqlmodel import select

        from app.llm_config.versions import prompt_status

        stored = session.exec(select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == world.house_nl)).one()
        assert prompt_status(stored.prompt_version) == "current"
        assert get_existing_breakdown(session, world.house_nl, "en") == [note]
        assert get_existing_breakdown(session, world.house_nl, "en", order=[LEGACY_MODEL]) is None
    data = _get(client, world, "/cards/stats")
    assert {"key": "gpt-6-luna", "count": 1} in data["by_model"]
    assert data["candidates"] == 1
    page = _get(client, world, "/cards/rows", state="current")
    assert page["items"][0]["writers"] == ["gpt-6-luna"]


def test_a_failed_breakdown_batch_is_retried_in_small_groups(client, world, monkeypatch):
    from app.services import batch_calls
    from app.services.grammar_breakdown_service import batch

    with Session(engine) as session:
        lemmas = []
        for i in range(7):
            concept = Concept(term=f"thing {i}", word_type="noun")
            session.add(concept)
            session.flush()
            lemma = Lemma(concept_id=concept.id, language_code="nl", entry_kind="word", term=f"ding {i}")
            session.add(lemma)
            lemmas.append(lemma)
        session.commit()
        ids = [lemma.id for lemma in lemmas]
    sizes = []

    def fake_call(prompt, **kwargs):
        asked = [i for i in ids if f"ding-{i}-" in prompt]
        sizes.append(len(asked))
        assert kwargs["timeout_s"] == batch_calls.BATCH_TIMEOUT_S
        if len(asked) == 7:
            raise TimeoutError("Request timed out.")
        note = {"feature": "Plural", "explanation": "dingen"}
        return {"items": [{"id": i, "notes": [note]} for i in asked]}, {"model_name": "m"}

    monkeypatch.setattr(batch, "call_llm_json", fake_call)
    monkeypatch.setattr(batch, "breakdown_source", lambda _s, lemma, _m: (f"ding-{lemma.id}-", "thing", None))
    done, usage = batch.generate_breakdowns_batched([(i, "en") for i in ids], overwrite=True)
    assert sorted(sizes) == [2, 5, 7]
    assert done == {(i, "en") for i in ids} and usage["llm_calls"] == 2


def test_prompt_filters_match_versions_before_paging_and_counting(client, world):
    from sqlmodel import select

    from app.llm_config.versions import breakdown_version, lemma_version
    from app.services.lemma_service.generation_context import LemmaGenerationContext

    model = current_model("text")
    f = CardsFilter.build(languages=["nl"], natives=["en"], prompt_status="outdated")
    params = {"language": ["nl"], "native": ["en"]}
    for level in ("lemmas", "cards"):
        for path in ("stats", "rows"):
            url = f"/{level}/{path}"
            assert _get(client, world, url, **params, prompt_status="untracked")["total"] == 1
            assert _get(client, world, url, **params, prompt_status="outdated")["total"] == 0

    with Session(engine) as session:
        lemma = session.get(LemmaVersion, (world.house_nl, model))
        notes = session.exec(select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == world.house_nl)).one()
        lemma.prompt_version = "old format"
        notes.prompt_version = "old format"
        session.commit()
        assert lemma_candidates(session, f) == [(world.house, "nl")]
        assert breakdown_candidates(session, f) == [(world.house_nl, "nl", "en")]
        for level in ("lemmas", "cards"):
            stats = _get(client, world, f"/{level}/stats", **params, prompt_status="outdated")
            assert stats["total"] == stats["candidates"] == 1
            assert _get(client, world, f"/{level}/rows", **params, prompt_status="outdated")["total"] == 1
            assert _get(client, world, f"/{level}/stats", **params, prompt_status="outdated", model="missing")["total"] == 0
        lemma.prompt_version = lemma_version("nl", LemmaGenerationContext("house", word_type="noun"), True, True)
        notes.prompt_version = breakdown_version("nl", "en", "word", None)
        session.add(LemmaVersion(lemma_id=world.house_nl, model=LEGACY_MODEL, content="{}", prompt_version="old"))
        session.commit()
        assert lemma_candidates(session, f) == []  # never overwrite a fresh target
        assert breakdown_candidates(session, f) == []
        assert _get(client, world, "/lemmas/stats", **params, prompt_status="outdated", model=model)["total"] == 0


def test_stale_prompts_make_the_current_models_work_again(client, world):
    """The admin's buttons (``stale_prompts``): outdated and untracked work of the current model is
    to make; the nightly jobs (without it) and work made with today's instructions leave it."""
    from sqlmodel import select

    from app.llm_config.versions import breakdown_version, lemma_version
    from app.services.lemma_service.generation_context import LemmaGenerationContext

    params = {"language": ["nl"], "native": ["en"]}
    nightly = CardsFilter.build(languages=["nl"], natives=["en"])
    f = CardsFilter.build(languages=["nl"], natives=["en"], stale_prompts=True)
    house = (world.house, "nl")
    notes_of_house = (world.house_nl, "nl", "en")

    def to_make(**extra):
        lemmas = _get(client, world, "/lemmas/stats", **params, **extra)
        cards = _get(client, world, "/cards/stats", **params, **extra)
        return lemmas["by_language"][0]["to_make"], cards["pairs"][0]["to_make"]

    plain = to_make()
    with Session(engine) as session:
        lemma = session.get(LemmaVersion, (world.house_nl, current_model("text")))
        notes = session.exec(select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == world.house_nl)).one()
        for version in (None, "old format"):  # untracked, outdated
            lemma.prompt_version = notes.prompt_version = version
            session.commit()
            assert house not in lemma_candidates(session, nightly)
            assert notes_of_house not in breakdown_candidates(session, nightly)
            assert house in lemma_candidates(session, f)
            assert notes_of_house in breakdown_candidates(session, f)
            assert to_make() == plain
            assert to_make(stale_prompts=True) == (plain[0] + 1, plain[1] + 1)
            for level in ("lemmas", "cards"):  # the model filter's "missing" has no made work
                url = f"/{level}/stats"
                assert (
                    _get(client, world, url, **params, stale_prompts=True, model="missing")["candidates"]
                    == _get(client, world, url, **params, model="missing")["candidates"]
                )
        lemma.prompt_version = lemma_version("nl", LemmaGenerationContext("house", word_type="noun"), True, True)
        notes.prompt_version = breakdown_version("nl", "en", "word", None)
        session.commit()
        assert house not in lemma_candidates(session, f)
        assert notes_of_house not in breakdown_candidates(session, f)
    assert to_make(stale_prompts=True) == plain
    # A prompt filter overrides it.
    assert not CardsFilter.build(stale_prompts=True, prompt_status="outdated").stale_prompts


def test_a_manual_run_makes_a_hand_typed_lemma_again_but_never_a_learners(client, world):
    from app.crons.jobs.vocab_lemma_candidates import rerun_version_target

    with Session(engine) as session:
        session.add(Lemma(concept_id=world.dog, language_code="nl", entry_kind="word"))  # the admin's, typed
        session.add(ConceptTopic(concept_id=world.dog, topic_id=world.topic, position=3))
        session.commit()
        nightly = CardsFilter.build(languages=["nl"])
        manual = CardsFilter.build(languages=["nl"], stale_prompts=True)
        dog, cat = (world.dog, "nl"), (world.cat, "nl")
        assert dog not in lemma_candidates(session, nightly)
        assert dog in lemma_candidates(session, manual)
        assert cat not in lemma_candidates(session, manual)  # a learner's own card
        for narrowed in ({"model": "missing"}, {"model": current_model("text")}, {"prompt_status": "untracked"}):
            assert dog not in lemma_candidates(session, CardsFilter.build(languages=["nl"], stale_prompts=True, **narrowed))
        # The run writes the lemma itself, in place (not a version next to the typed text).
        assert rerun_version_target(session, world.dog, "nl") is None

    def to_make(**extra):
        return _get(client, world, "/lemmas/stats", language=["nl"], **extra)["by_language"][0]["to_make"]

    assert to_make(stale_prompts=True) == to_make() + 2  # dog (typed) and house (untracked prompt)


def test_each_row_says_how_fresh_its_instructions_are(client, world):
    from sqlmodel import select

    from app.llm_config.versions import breakdown_version, lemma_version
    from app.services.lemma_service.generation_context import LemmaGenerationContext

    params = {"language": ["nl"], "native": ["en"]}

    def bars():
        lemmas = _get(client, world, "/lemmas/stats", **params)["by_language"][0]
        cards = _get(client, world, "/cards/stats", **params)["pairs"][0]
        return [(r["prompt_current"], r["prompt_outdated"], r["prompt_untracked"]) for r in (lemmas, cards)]

    assert bars() == [(0, 0, 1), (0, 0, 1)]
    with Session(engine) as session:
        lemma = session.get(LemmaVersion, (world.house_nl, current_model("text")))
        notes = session.exec(select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == world.house_nl)).one()
        lemma.prompt_version = notes.prompt_version = "old format"
        session.commit()
        assert bars() == [(0, 1, 0), (0, 1, 0)]
        lemma.prompt_version = lemma_version("nl", LemmaGenerationContext("house", word_type="noun"), True, True)
        notes.prompt_version = breakdown_version("nl", "en", "word", None)
        session.commit()
    assert bars() == [(1, 0, 0), (1, 0, 0)]
    for level in ("lemmas", "cards"):
        assert _get(client, world, f"/{level}/rows", **params, prompt_status="current")["total"] == 1


def test_several_topics_split_the_language_and_pair_rows_by_pack(client: TestClient, world):
    """A row per language (pair) and pack, pack by pack in level order; its count is what the
    generate button makes with that one topic and language (pair)."""
    with Session(engine) as session:
        second = Topic(name="A1.2 Vocab", visibility="public", word_type="words")
        private = Topic(name="A1.0 Mine", visibility="private", word_type="words")
        session.add_all([second, private])
        session.flush()
        # house is on two packs: it counts in both.
        session.add_all([
            ConceptTopic(concept_id=world.dog, topic_id=second.id, position=1),
            ConceptTopic(concept_id=world.house, topic_id=second.id, position=2),
            ConceptTopic(concept_id=world.cat, topic_id=private.id, position=1),
        ])
        session.commit()
        second_id, private_id = second.id, private.id
    topics = [world.topic, second_id, private_id]

    # One picked topic: its rows, a row per language (pair) with the topic's name.
    one = _get(client, world, "/lemmas/stats")
    assert [(r["topic"], r["key"]) for r in one["by_language_topic"]] == [("A1.1 Vocab", "fr"), ("A1.1 Vocab", "nl")]
    assert {p["topic"] for p in _get(client, world, "/cards/stats")["topic_pairs"]} == {"A1.1 Vocab"}
    # No topic picked: the topics holding a concept under the filters (dog, on the second pack,
    # is the only A2 concept); with "only ... with users", only topics some user follows or owns.
    base = {k: v for k, v in SCOPE.items()}
    by_cefr = client.get(f"{BASE}/lemmas/stats", params={**base, "cefr": ["A2"]}, headers=world.headers).json()
    assert {r["topic"] for r in by_cefr["by_language_topic"]} == {"A1.2 Vocab"}
    followed = client.get(
        f"{BASE}/lemmas/stats", params={**base, "cefr": ["A2"], "user_languages": True}, headers=world.headers,
    ).json()
    assert followed["by_language_topic"] == []  # nobody follows the second pack
    everything = client.get(f"{BASE}/lemmas/stats", params=base, headers=world.headers).json()
    assert {r["topic"] for r in everything["by_language_topic"]} >= {"A1.1 Vocab", "A1.2 Vocab", "A1.0 Mine"}

    lemmas = _get(client, world, "/lemmas/stats", topic_id=topics)
    rows = lemmas["by_language_topic"]
    # As the nightly job makes them: cat in French (missing, A1.1; also on the private pack), house
    # in French (another model's, also on A1.2). Then the packs nobody follows: public ones in
    # level order, then the private one.
    expected = [
        ("A1.1 Vocab", "fr"), ("A1.1 Vocab", "nl"), ("A1.2 Vocab", "fr"), ("A1.2 Vocab", "nl"),
        ("A1.0 Mine", "fr"), ("A1.0 Mine", "nl"),
    ]
    assert [(r["topic"], r["key"]) for r in rows] == expected
    assert [r["order"] for r in rows] == list(range(6))
    assert {r["key"]: r["order"] for r in lemmas["by_language"]} == {"fr": 0, "nl": 1}
    # Prompt versions and the model filter are the view's: they never move a row.
    for view in ({"stale_prompts": True}, {"prompt_status": "untracked"}, {"model": current_model("text")}):
        again = _get(client, world, "/lemmas/stats", topic_id=topics, **view)["by_language_topic"]
        assert [(r["topic"], r["key"]) for r in again] == [e for e in expected if e in {(r["topic"], r["key"]) for r in again}]
    by = {(r["topic_id"], r["key"]): r for r in rows}
    alone = {**one["by_language"][1], "topic_id": world.topic, "topic": "A1.1 Vocab"}
    assert {**by[(world.topic, "nl")], "order": 0} == {**alone, "order": 0}
    second_nl = by[(second_id, "nl")]
    assert (second_nl["current"], second_nl["missing"], second_nl["prompt_untracked"]) == (1, 1, 1)  # house, dog
    # The whole filter counts a concept once; the packs each count theirs.
    assert sum(r["missing"] for r in lemmas["by_language"]) == 3
    assert sum(r["missing"] for r in rows) == 3 + 1  # cat in fr: on A1.1 and on the private pack

    cards = _get(client, world, "/cards/stats", topic_id=topics)
    pairs = cards["topic_pairs"]
    # The job would write cat's Dutch notes: that row first, then those it has nothing to make
    # for, then the packs nobody follows.
    assert [(p["topic"], p["language"], p["native"]) for p in pairs] == [
        ("A1.1 Vocab", "nl", "en"), ("A1.1 Vocab", "fr", "en"), ("A1.1 Vocab", "fr", "nl"),
        ("A1.2 Vocab", "fr", "en"), ("A1.2 Vocab", "fr", "nl"), ("A1.2 Vocab", "nl", "en"),
        ("A1.0 Mine", "nl", "en"),
    ]
    assert [p["order"] for p in pairs] == list(range(len(pairs)))
    assert {(p["language"], p["native"]): p["order"] for p in cards["pairs"]} == {("nl", "en"): 0, ("fr", "en"): 1, ("fr", "nl"): 2}

    with Session(engine) as session:
        scope = CardsFilter.build(topic_ids=topics, languages=SCOPE["language"], natives=SCOPE["native"])
        for row in rows:
            made = lemma_candidates(session, replace(scope, topic_ids=(row["topic_id"],), languages=(row["key"],)))
            assert len(made) == row["to_make"]
        assert lemma_candidates(session, replace(scope, topic_ids=(second_id,), languages=("nl",))) == [(world.dog, "nl")]
        for pair in pairs:
            made = breakdown_candidates(
                session, replace(scope, topic_ids=(pair["topic_id"],), languages=(pair["language"],), natives=(pair["native"],)),
            )
            assert len(made) == pair["to_make"]


def test_a_manual_run_makes_what_the_nightly_job_makes_before_what_it_makes_again(client: TestClient, world):
    """Work with other instructions (``stale_prompts``) comes after the missing and older work,
    also when it is on a lower pack: the run starts where the rows on top are."""
    with Session(engine) as session:
        second = Topic(name="A1.2 Vocab", visibility="public", word_type="words")
        session.add(second)
        session.flush()
        session.add(ConceptTopic(concept_id=world.dog, topic_id=second.id, position=1))
        session.commit()
        _follower(session, "en", "nl", second.id)
        _follower(session, "en", "fr", second.id)
        topics = [world.topic, second.id]
        nightly = CardsFilter.build(topic_ids=topics, languages=["nl", "fr"], natives=["en", "nl"])
        manual = replace(nightly, stale_prompts=True)
        made = lemma_candidates(session, nightly)
        again = lemma_candidates(session, manual)
        assert again[:len(made)] == made and (world.dog, "nl") in made
        assert again[len(made):] == [(world.house, "nl")]  # on A1.1, untracked instructions: last
        notes = breakdown_candidates(session, nightly)
        notes_again = breakdown_candidates(session, manual)
        assert notes_again[:len(notes)] == notes
        assert notes_again[len(notes):] == [(world.house_nl, "nl", "en")]


def test_only_with_users_keeps_a_language_or_pair_on_the_topics_its_users_have(client: TestClient, world):
    """A language (pair) with users counts only on topics those users follow or own: the scope of
    the tab's checkbox and of the nightly jobs' first pass."""
    from app.crons.prefill_scope import scheduled_items

    with Session(engine) as session:
        second = Topic(name="A1.2 Vocab", visibility="public", word_type="words")
        tree = Concept(user_id=None, term="tree", cefr="A1", word_type="noun")
        session.add_all([second, tree])
        session.flush()
        session.add(ConceptTopic(concept_id=tree.id, topic_id=second.id, position=1))
        tree_nl = Lemma(concept_id=tree.id, language_code="nl", entry_kind="word")
        session.add_all([tree_nl, Lemma(concept_id=tree.id, language_code="en", entry_kind="word")])
        session.flush()
        session.add(LemmaVersion(lemma_id=tree_nl.id, model=current_model("text"), content="{}"))
        session.commit()
        second_id, tree_id, tree_nl_id = second.id, tree.id, tree_nl.id
    topics = [world.topic, second_id]

    def rows():
        lemmas = _get(client, world, "/lemmas/stats", topic_id=topics, user_languages=True)
        cards = _get(client, world, "/cards/stats", topic_id=topics, user_languages=True)
        return (
            {(r["topic"], r["key"]) for r in lemmas["by_language_topic"]},
            {(p["topic"], p["language"], p["native"]) for p in cards["topic_pairs"]},
            {(p["language"], p["native"]): p["total"] for p in cards["pairs"]},
        )

    # Nobody follows A1.2 yet: no row for it, and nothing of it to make.
    packs, pairs, totals = rows()
    assert packs == {("A1.1 Vocab", "nl"), ("A1.1 Vocab", "fr")}
    assert {p[0] for p in pairs} == {"A1.1 Vocab"} and totals[("nl", "en")] == 2  # house and cat
    with Session(engine) as session:
        scoped = CardsFilter.build(topic_ids=topics, languages=SCOPE["language"], natives=SCOPE["native"], user_languages=True)
        assert (tree_id, "fr") not in lemma_candidates(session, scoped)
        assert (tree_nl_id, "nl", "en") not in breakdown_candidates(session, scoped)
        assert (tree_id, "fr") in lemma_candidates(session, replace(scoped, user_languages=False))
        assert _get(client, world, "/lemmas/rows", topic_id=topics, user_languages=True)["total"] == 3
        # An English speaker who learns Dutch follows it: Dutch (and that pair) on A1.2, not French.
        _follower(session, "en", "nl", second_id)
        assert (tree_id, "fr") not in lemma_candidates(session, scoped)
        assert (tree_nl_id, "nl", "en") in breakdown_candidates(session, scoped)
        assert (tree_nl_id, "nl", "en") in scheduled_items("breakdown", topics=topics)
    packs, pairs, totals = rows()
    assert packs == {("A1.1 Vocab", "nl"), ("A1.1 Vocab", "fr"), ("A1.2 Vocab", "nl")}
    assert {p for p in pairs if p[0] == "A1.2 Vocab"} == {("A1.2 Vocab", "nl", "en")}
    assert totals[("nl", "en")] == 3
    assert _get(client, world, "/lemmas/rows", topic_id=topics, user_languages=True)["total"] == 4


def test_a_sentences_pack_gets_rows_like_a_words_pack(client: TestClient, world):
    """What a pack holds never decides: every pack under the filters gets its rows."""
    with Session(engine) as session:
        phrases = Topic(name="Easy Phrases", visibility="public", word_type="sentences")
        session.add(phrases)
        session.flush()
        hello = Concept(user_id=None, term="Good morning", word_type="sentence")
        session.add(hello)
        session.flush()
        session.add(ConceptTopic(concept_id=hello.id, topic_id=phrases.id, position=1))
        session.commit()
        _follower(session, "en", "nl", phrases.id, count=8)
        _follower(session, "en", "nl", world.topic)
        hello_id = hello.id

    params = {**SCOPE, "user_languages": True}
    for level, rows in (("lemmas", "by_language_topic"), ("cards", "topic_pairs")):
        stats = client.get(f"{BASE}/{level}/stats", params=params, headers=world.headers).json()
        if level == "lemmas":  # the sentence has no lemma yet: no card
            assert {r["topic"] for r in stats[rows]} == {"A1.1 Vocab", "Easy Phrases"}
        assert "packs_total" not in stats  # no pages of packs: the chart pages through the rows
    # The nightly job's list takes the sentence first too: its pack has the most users.
    with Session(engine) as session:
        work = lemma_candidates(session, CardsFilter(languages=("nl",), user_languages=True))
    assert work[0][0] == hello_id


def _speakers(session: Session, **counts: int) -> None:
    for code, n in counts.items():
        session.get(Language, code).speakers = n
    session.commit()


@pytest.fixture
def big_and_small(world) -> SimpleNamespace:
    """house in nl, fr, en, it, zh and is; followers (``world``): en-nl, en-fr and nl-fr."""
    text = current_model("text")
    with Session(engine) as session:
        for code in ("it", "zh", "is"):
            ensure_lang(session, code)
        _speakers(session, en=1500, zh=1200, fr=300, it=80, nl=25, **{"is": 1})
        for code in ("it", "zh", "is"):
            lemma = Lemma(concept_id=world.house, language_code=code, entry_kind="word")
            session.add(lemma)
            session.flush()
            session.add(LemmaVersion(lemma_id=lemma.id, model=text, content="{}"))
        session.commit()
    return world


def test_without_filters_the_pairs_no_user_has_follow_by_the_speakers_of_both_languages(client: TestClient, big_and_small):
    """No topic picked and "only with users" off: every pair with lemmas in both languages has a
    row; those with users first, the others by how many people speak both languages."""
    world = big_and_small
    scope = {"language": ["fr", "is", "it", "nl", "zh"], "native": ["en", "fr", "is", "it", "zh"]}

    def rows(**params) -> list[dict]:
        response = client.get(f"{BASE}/cards/stats", params={**scope, **params}, headers=world.headers)
        assert response.status_code == 200, response.text
        return response.json()["topic_pairs"]

    shown = rows()
    used = [p for p in shown if p["users"]]
    assert used and shown[:len(used)] == used  # first
    others = [(p["native"], p["language"]) for p in shown[len(used):]]
    # French and Italian (300 x 80) come before Mandarin and Icelandic (1200 x 1), which the
    # learning language's speakers alone would put on top.
    assert others.index(("fr", "it")) < others.index(("is", "zh"))
    size = {"en": 1500, "zh": 1200, "fr": 300, "it": 80, "nl": 25, "is": 1}
    reach = [size[n] * size[t] for n, t in others]
    assert reach == sorted(reach, reverse=True)
    assert [p["order"] for p in shown] == list(range(len(shown)))
    # The same rows as with that topic picked; with the box on only those with users.
    assert rows(topic_id=[world.topic]) == shown
    assert {(p["native"], p["language"]) for p in rows(user_languages=True)} == {(p["native"], p["language"]) for p in used}


def test_the_rows_of_pairs_without_users_are_capped_and_counted(client: TestClient, big_and_small, monkeypatch):
    from app.services.admin_cards import levels

    whole = _get(client, big_and_small, "/cards/stats", language=[], native=[])
    used = [p for p in whole["topic_pairs"] if p["users"]]
    assert whole["pairs_left_out"] == 0 and len(whole["topic_pairs"]) > len(used) + 2
    monkeypatch.setattr(levels, "MAX_ROWS_WITHOUT_USERS", 2)
    cut = _get(client, big_and_small, "/cards/stats", language=[], native=[])
    assert cut["topic_pairs"] == whole["topic_pairs"][:len(used) + 2]
    assert cut["pairs_left_out"] == len(whole["topic_pairs"]) - len(used) - 2


def test_a_manual_run_is_the_nightly_list_then_what_no_user_has(client: TestClient, big_and_small):
    """The one difference between the cron and a manual run: the box off adds, after all the cron
    makes, what no user has, in the order of the rows."""
    from app.crons.prefill_scope import scheduled_items

    with Session(engine) as session:
        box_on = CardsFilter.build(user_languages=True)
        box_off = replace(box_on, user_languages=False)
        for kind, listed in (("breakdown", breakdown_candidates), ("lemma", lemma_candidates)):
            nightly = scheduled_items(kind)
            assert listed(session, box_on) == nightly
            manual = listed(session, box_off)
            assert manual[:len(nightly)] == nightly and len(manual) > len(nightly)
        rest = [(p["native"], p["language"]) for p in _get(
            client, big_and_small, "/cards/stats", language=[], native=[],
        )["topic_pairs"] if not p["users"] and p["to_make"]]
        extra = breakdown_candidates(session, box_off)[len(breakdown_candidates(session, box_on)):]
        assert list(dict.fromkeys((native, lang) for _lid, lang, native in extra)) == rest


def test_a_row_without_users_never_stands_among_those_with_users(client: TestClient, world):
    """cat is also on a pack nobody follows: the job makes it (for the pack that is followed), but
    that pack's row has no users."""
    with Session(engine) as session:
        other = Topic(name="A1.0 Mine", visibility="private", word_type="words")
        session.add(other)
        session.flush()
        session.add(ConceptTopic(concept_id=world.cat, topic_id=other.id, position=1))
        session.commit()
        topics = [world.topic, other.id]
    for path, key in (("/cards/stats", "topic_pairs"), ("/lemmas/stats", "by_language_topic")):
        rows = _get(client, world, path, topic_id=topics)[key]
        users = [bool(r.get("users") or r.get("users_native") or r.get("users_learning")) for r in rows]
        assert users == sorted(users, reverse=True) and not all(users), path
