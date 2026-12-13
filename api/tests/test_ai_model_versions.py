"""AI content keeps a version per model; a user sees their pick, older versions as fallback."""
from unittest.mock import patch

import pytest
from factories import bearer, ensure_lang, learn_in, make_card, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import LemmaEntryKind
from app.models.models import Concept, GrammarBreakdown, Lemma
from app.services import ai_model_service
from app.services.ai_model_service import model_order, pick_version
from app.services.grammar_breakdown_service.service import (
    get_existing_breakdown,
    get_or_create_breakdown,
)

NEW, OLD = "gpt-6.1-terra", "gpt-5-mini"


@pytest.fixture
def two_text_models(monkeypatch):
    monkeypatch.setattr(ai_model_service, "admin_models", lambda kind: [NEW, OLD])
    monkeypatch.setattr(ai_model_service, "current_model", lambda kind: NEW)
    monkeypatch.setattr(
        "app.services.grammar_breakdown_service.service.current_model", lambda kind: NEW,
    )
    monkeypatch.setattr("app.services.auth_service.profile.admin_models", lambda kind: [NEW, OLD])


class _V:
    def __init__(self, model):
        self.model = model


def test_newest_walks_the_admin_list_and_a_pin_goes_first(two_text_models):
    assert model_order("text") == [NEW, OLD]
    assert model_order("text", "newest") == [NEW, OLD]
    assert model_order("text", OLD) == [OLD, NEW]
    assert model_order("text", "unknown-model") == [NEW, OLD]


def test_pick_falls_back_and_hides_models_off_the_list():
    old, new, hidden = _V(OLD), _V(NEW), _V("gpt-4o")
    assert pick_version([old, new], [NEW, OLD]) is new
    assert pick_version([old], [NEW, OLD]) is old
    assert pick_version([old, new], [OLD, NEW]) is old
    assert pick_version([hidden], [NEW, OLD]) is None


def test_the_current_model_is_never_left_off_the_admin_list(monkeypatch):
    """Content the current model just made (a generated or uploaded image) must stay visible."""
    monkeypatch.setattr(ai_model_service, "current_model", lambda kind: NEW)
    monkeypatch.setattr("app.services.platform_config.service.get_raw", lambda key: [OLD, "gpt-4o"])
    assert ai_model_service.admin_models("image") == [OLD, "gpt-4o", NEW]
    monkeypatch.setattr("app.services.platform_config.service.get_raw", lambda key: [NEW, OLD])
    assert ai_model_service.admin_models("text") == [NEW, OLD]


def _lemma_with_old_breakdown() -> int:
    with Session(engine) as session:
        ensure_lang(session, "nl", "Dutch")
        ensure_lang(session, "en", "English")
        user = make_user(session, lang_native="en", lang_learning="nl")
        learn_in(session, user, "nl", native="en")
        card = make_card(session, user_id=user.id, term="bank", language_code="nl")
        lemma = session.get(Lemma, card.lemma_id)
        lemma.entry_kind = LemmaEntryKind.WORD
        session.add(lemma)
        session.add(GrammarBreakdown(
            lemma_id=card.lemma_id, explanation_language_code="en", model=OLD,
            explanation='[{"feature": "Plural", "explanation": "banken"}]',
        ))
        session.commit()
        return card.lemma_id


def _fake_llm(*_args, **_kwargs):
    return {"notes": [{"feature": "Usage", "explanation": "op de bank zitten"}]}, {"model_name": NEW}


@pytest.mark.usefixtures("client", "two_text_models")
def test_older_version_is_the_fallback_until_a_rerun_adds_the_new_one():
    lemma_id = _lemma_with_old_breakdown()
    with Session(engine) as session, patch(
        "app.services.grammar_breakdown_service.service.call_llm_json", side_effect=_fake_llm,
    ) as llm:
        # Newest wanted, only the old version exists: served, nothing generated.
        assert get_or_create_breakdown(session, lemma_id, "en")[0]["feature"] == "Plural"
        assert llm.call_count == 0

        # A rerun with the current model adds its version next to the old one.
        items = get_or_create_breakdown(session, lemma_id, "en", order=[NEW])
        session.commit()
        assert items[0]["feature"] == "Usage" and llm.call_count == 1

        models = sorted(r.model for r in session.exec(select(GrammarBreakdown)).all())
        assert models == sorted([OLD, NEW])
        assert get_existing_breakdown(session, lemma_id, "en")[0]["feature"] == "Usage"
        assert get_existing_breakdown(session, lemma_id, "en", [OLD, NEW])[0]["feature"] == "Plural"


@pytest.mark.usefixtures("client", "two_text_models")
def test_current_model_left_off_the_list_is_served_not_regenerated():
    """A valid current-model breakdown outside the order is returned, not deleted and paid for again."""
    lemma_id = _lemma_with_old_breakdown()
    with Session(engine) as session:
        session.add(GrammarBreakdown(
            lemma_id=lemma_id, explanation_language_code="en", model=NEW,
            explanation='[{"feature": "Usage", "explanation": "op de bank zitten"}]',
        ))
        session.commit()
    with Session(engine) as session, patch(
        "app.services.grammar_breakdown_service.service.call_llm_json", side_effect=_fake_llm,
    ) as llm:
        for _ in range(2):
            items = get_or_create_breakdown(session, lemma_id, "en", order=["gpt-4o"])
            session.commit()
            assert items[0]["feature"] == "Usage"
        assert llm.call_count == 0
        assert len(session.exec(select(GrammarBreakdown)).all()) == 2


@pytest.mark.usefixtures("two_text_models")
def test_user_picks_a_model_and_sees_its_version(client):
    lemma_id = _lemma_with_old_breakdown()
    with Session(engine) as session:
        session.add(GrammarBreakdown(
            lemma_id=lemma_id, explanation_language_code="en", model=NEW,
            explanation='[{"feature": "Usage", "explanation": "op de bank zitten"}]',
        ))
        session.commit()
        user = make_user(session, lang_native="en", lang_learning="nl")
        # The reader's own card: a breakdown is only served for a card the user can see.
        concept = session.get(Concept, session.get(Lemma, lemma_id).concept_id)
        concept.user_id = user.id
        session.add(concept)
        session.commit()
        headers = bearer(user)

    def feature():
        r = client.get(f"/api/v1/grammar-breakdown/{lemma_id}?only_from_db=true", headers=headers)
        assert r.status_code == 200, r.text
        return r.json()["breakdown"][0]["feature"]

    assert feature() == "Usage"
    r = client.get("/api/v1/auth/ai-models", headers=headers)
    assert r.json()["text"] == {"selected": "newest", "options": [NEW, OLD]}

    assert client.patch("/api/v1/auth/ai-models", json={"text_model": OLD}, headers=headers).status_code == 200
    assert feature() == "Plural"
    assert client.patch("/api/v1/auth/ai-models", json={"text_model": "nope"}, headers=headers).status_code >= 400
    assert client.patch("/api/v1/auth/ai-models", json={"text_model": "newest"}, headers=headers).json()[
        "text"]["selected"] == "newest"
    assert feature() == "Usage"


def _content(text: str) -> dict:
    return {"ipa": "", "description": text, "entry_kind": "word", "scripts": {}, "word": None}


@pytest.mark.usefixtures("client", "two_text_models")
def test_the_breakdown_goes_with_the_lemma_version_shown():
    """Only OLD's text exists: NEW's notes (about other text) are never shown with it."""
    from app.services.lemma_service.versions import store_version

    lemma_id = _lemma_with_old_breakdown()
    with Session(engine) as session:
        store_version(session, lemma_id, OLD, _content("old"))
        session.add(GrammarBreakdown(
            lemma_id=lemma_id, explanation_language_code="en", model=OLD,
            explanation='[{"feature": "Plural", "explanation": "banken"}]',
        ))
        session.add(GrammarBreakdown(
            lemma_id=lemma_id, explanation_language_code="en", model=NEW,
            explanation='[{"feature": "Usage", "explanation": "op de bank zitten"}]',
        ))
        session.commit()
        assert get_existing_breakdown(session, lemma_id, "en")[0]["feature"] == "Plural"  # OLD's
        store_version(session, lemma_id, NEW, _content("new"))
        session.commit()
        # NEW's text is new: its earlier notes went with it, so nothing to show until they are made.
        assert get_existing_breakdown(session, lemma_id, "en") is None
        assert get_existing_breakdown(session, lemma_id, "en", [OLD, NEW])[0]["feature"] == "Plural"
        assert {r.model for r in session.exec(select(GrammarBreakdown)).all()} == {OLD}


@pytest.mark.usefixtures("client", "two_text_models")
def test_making_the_lemma_again_drops_its_models_breakdowns():
    """Even when the text comes out the same: the prefill makes the notes again from it."""
    from app.services.lemma_service.versions import store_version

    lemma_id = _lemma_with_old_breakdown()
    with Session(engine) as session:
        store_version(session, lemma_id, OLD, _content("old"))
        session.add(GrammarBreakdown(
            lemma_id=lemma_id, explanation_language_code="en", model=OLD,
            explanation='[{"feature": "Plural", "explanation": "banken"}]',
        ))
        session.commit()
        store_version(session, lemma_id, OLD, _content("old"))
        session.commit()
        assert get_existing_breakdown(session, lemma_id, "en") is None


@pytest.mark.usefixtures("client", "two_text_models")
def test_no_notes_are_made_for_text_only_an_older_model_wrote():
    """They would not be shown: the lemma has to be made by the newest model first."""
    from app.services.lemma_service.versions import store_version

    lemma_id = _lemma_with_old_breakdown()
    with Session(engine) as session, patch(
        "app.services.grammar_breakdown_service.service.call_llm_json", side_effect=_fake_llm,
    ) as llm:
        store_version(session, lemma_id, OLD, _content("old"))
        session.commit()
        with pytest.raises(ValueError, match="make the lemma first"):
            get_or_create_breakdown(session, lemma_id, "en", order=[NEW])
        assert llm.call_count == 0
