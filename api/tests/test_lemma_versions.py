"""Lemma content keeps a version per text model; a user sees their pick, older versions as fallback."""
import json
from unittest.mock import patch

import pytest
from factories import bearer, ensure_lang, ensure_script, learn_in, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs.vocab_lemma import run as run_prefill
from app.crons.jobs.vocab_lemma_candidates import lemma_needing_version
from app.models.models import (
    Concept,
    ConceptTopic,
    GrammarBreakdown,
    Lemma,
    LemmaScript,
    LemmaVersion,
    Topic,
    User,
    UserLemmaScript,
)
from app.schemas.lemma import UpdateLemmaRequest
from app.services import ai_model_service
from app.services.admin_cards.candidates import lemma_candidates
from app.services.admin_cards.filters import CardsFilter
from app.services.concept_service.deletion import (
    delete_concept_and_associated_resources,
)
from app.services.lemma_service.mutation import update_lemma_for_editor
from app.services.lemma_service.script import get_default_script_text_for_lemma
from app.services.lemma_service.service import create_or_update_lemma_from_llm_data
from app.services.lemma_service.versions import default_text_as_shown, store_version
from tests.lessons.conftest import FILTER_CONFIG
from tests.lessons.helpers import _create_concept_unit

NEW, OLD = "gpt-6.1-terra", "gpt-5-mini"

# The admin's list, newest first; a test reorders it as the admin would.
ADMIN_ORDER = [NEW, OLD]


def admin_puts_first(model: str | None) -> None:
    """The admin's list with ``model`` on top (None: back to newest first)."""
    ADMIN_ORDER[:] = [NEW, OLD] if model is None else [model] + [m for m in (NEW, OLD) if m != model]

LATIN = 1


@pytest.fixture
def two_text_models(monkeypatch):
    ADMIN_ORDER[:] = [NEW, OLD]
    monkeypatch.setattr(ai_model_service, "admin_models", lambda kind: list(ADMIN_ORDER))
    for where in (
        "app.services.lemma_service.versions.admin_models",
    ):
        monkeypatch.setattr(where, lambda kind: list(ADMIN_ORDER))
    for where in (
        "app.services.ai_model_service.current_model",
        "app.services.lemma_service.service.current_model",
        "app.services.lemma_service.generation.current_model",
        "app.services.grammar_breakdown_service.service.current_model",
        "app.services.grammar_breakdown_service.card_prefill.current_model",
        "app.crons.jobs.vocab_lemma_candidates.current_model",
    ):
        monkeypatch.setattr(where, lambda kind: NEW)


def _llm(term: str, description: str, *, ipa: str = "bank") -> dict:
    return {
        "entry_kind": "word",
        "description": description,
        "ipa": ipa,
        "lemma_word": {"pos": "noun", "gender": "feminine", "article": "de", "example_sentence": f"De {term}."},
        "scripts": [{"script_code": "latin", "text": term}],
    }


def _setup(*, topic: bool = True) -> tuple[int, int]:
    """A Dutch concept (on a topic: lemmas update in place) and its owner."""
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        ensure_script(session, "nl", script_id=LATIN)
        ensure_lang(session, "nl").has_gender = True
        user = make_user(session, lang_native="en", lang_learning="nl")
        concept = Concept(user_id=user.id, term="bank")
        session.add(concept)
        session.flush()
        if topic:
            t = Topic(name="A1 Vocab")
            session.add(t)
            session.flush()
            session.add(ConceptTopic(concept_id=concept.id, topic_id=t.id))
        session.commit()
        return concept.id, user.id


def _generate(concept_id: int, data: dict, model: str) -> int:
    with Session(engine) as session:
        lemma = create_or_update_lemma_from_llm_data(
            session, concept_id, "nl", data, schedule_grammar_breakdown_prefill_enabled=False, model=model,
        )
        return lemma.id


def _versions(lemma_id: int) -> dict[str, dict]:
    with Session(engine) as session:
        rows = session.exec(select(LemmaVersion).where(LemmaVersion.lemma_id == lemma_id)).all()
        return {r.model: json.loads(r.content) for r in rows}


def _concept_lemma(client, concept_id: int, headers: dict) -> dict:
    r = client.get(f"/api/v1/lemmas/concept/{concept_id}", headers=headers)
    assert r.status_code == 200, r.text
    return r.json()[0]


@pytest.mark.usefixtures("two_text_models")
def test_each_generation_is_kept_as_its_models_version_and_the_admin_picks(client):
    concept_id, user_id = _setup()
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    assert _versions(lemma_id)[OLD] == {
        "ipa": "bank", "description": "Een zitmeubel.", "entry_kind": "word",
        "scripts": {str(LATIN): "Bank"},
        "word": {"pos": "noun", "gender": "feminine", "article": "de", "example_sentence": "De Bank.", "variant_kind": None, "variant_text": None},
    }
    with Session(engine) as session:
        session.add(GrammarBreakdown(lemma_id=lemma_id, explanation_language_code="en", model=OLD,
                                     explanation='[{"feature": "a", "explanation": "b"}]'))
        session.add(GrammarBreakdown(lemma_id=lemma_id, explanation_language_code="en", model=NEW,
                                     explanation='[{"feature": "c", "explanation": "d"}]'))
        session.commit()

    # A regeneration with the new model: canonical rows become its output (same lemma id),
    # the old version and the old model's breakdown stay; the new model's stale breakdown goes.
    assert _generate(concept_id, _llm("Sofa", "Een bank om op te zitten.", ipa="soːfa"), NEW) == lemma_id
    assert set(_versions(lemma_id)) == {OLD, NEW}
    with Session(engine) as session:
        assert get_default_script_text_for_lemma(session, lemma_id) == "Sofa"
        assert [b.model for b in session.exec(select(GrammarBreakdown)).all()] == [OLD]
        user = session.get(User, user_id)
        headers = bearer(user)

    newest = _concept_lemma(client, concept_id, headers)
    assert (newest["translation"], newest["description"], newest["ipa"]) == ("Sofa", "Een bank om op te zitten.", "soːfa")

    admin_puts_first(OLD)
    pinned = _concept_lemma(client, concept_id, headers)
    assert (pinned["translation"], pinned["description"], pinned["ipa"]) == ("Bank", "Een zitmeubel.", "bank")
    assert pinned["script_texts"][0]["text"] == "Bank"
    assert pinned["lemma_word"]["example_sentence"] == "De Bank."
    assert pinned["id"] == lemma_id


@pytest.mark.usefixtures("two_text_models")
def test_user_edits_win_over_every_version(client):
    concept_id, user_id = _setup()
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    with Session(engine) as session:
        user = session.get(User, user_id)
        update_lemma_for_editor(session, lemma_id=lemma_id, current_user=user,
                                request=UpdateLemmaRequest(description="Mijn eigen uitleg."))
        session.add(user)
        session.commit()
        headers = bearer(user)
    # The rerun adds the new model's version next to the canonical rows.
    with Session(engine) as session:
        store_version(session, lemma_id, NEW, {
            "ipa": "soːfa", "description": "Nieuw.", "entry_kind": "word",
            "scripts": {str(LATIN): "Sofa"}, "word": None,
        })
        session.commit()

    shown = _concept_lemma(client, concept_id, headers)
    assert shown["translation"] == "Sofa"  # AI text: the newest version
    assert shown["ipa"] == "soːfa"
    assert shown["description"] == "Mijn eigen uitleg."  # edited: stays for everyone
    assert shown["lemma_word"]["article"] == "de"  # the new version has no word data


@pytest.mark.usefixtures("two_text_models")
def test_deleting_a_concept_removes_its_lemmas_versions():
    concept_id, _ = _setup(topic=False)
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    assert _versions(lemma_id)
    with Session(engine) as session:
        delete_concept_and_associated_resources(session, concept_id)
        assert not session.exec(select(LemmaVersion)).all()


def _fake_llm(*_args, **_kwargs):
    return _llm("Sofa", "Een bank om op te zitten.", ipa="soːfa"), {"model_name": NEW}


def _candidates(session, languages):
    return lemma_candidates(session, CardsFilter.build(languages=sorted(languages)))


@pytest.mark.usefixtures("client", "two_text_models")
def test_prefill_adds_the_current_models_version_without_touching_the_lemma():
    """A lemma without the current model's version is missing: the prefill adds that version only."""
    concept_id, user_id = _setup()
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    with Session(engine) as session:
        session.add(UserLemmaScript(user_id=user_id, lemma_id=lemma_id, script_id=LATIN, leitner_bin=3))
        session.commit()
        assert _candidates(session, {"nl"}) == [(concept_id, "nl")]

    def batch_answer(prompt, **_kwargs):
        card = _llm("Sofa", "Een bank om op te zitten.", ipa="soːfa")
        return {"items": [{"id": concept_id, **card}]}, {"model_name": NEW}

    with Session(engine) as session, patch(
        "app.services.lemma_service.generation_batch.call_llm_json", side_effect=batch_answer,
    ) as llm:
        stats = run_prefill(session, max_items=10, items=_candidates(session, {"nl"}))
    assert stats["filled"] == 1 and llm.call_count == 1

    assert _versions(lemma_id)[NEW]["description"] == "Een bank om op te zitten."
    assert _versions(lemma_id)[OLD]["description"] == "Een zitmeubel."
    with Session(engine) as session:
        lemma = session.get(Lemma, lemma_id)
        assert session.get(LemmaVersion, (lemma_id, NEW)).prompt_version
        assert lemma.description == "Een zitmeubel."  # canonical rows untouched
        assert session.exec(select(LemmaScript.text).where(LemmaScript.lemma_id == lemma_id)).all() == ["Bank"]
        assert session.exec(select(UserLemmaScript.leitner_bin)).all() == [3]
        assert lemma_needing_version(session, concept_id, "nl") is None  # has the current model's now
        # The new model's breakdown is made from the text its version shows.
        assert default_text_as_shown(session, lemma_id, "Bank", [NEW]) == "Sofa"
        assert default_text_as_shown(session, lemma_id, "Bank", [OLD]) == "Bank"


@pytest.mark.usefixtures("client", "two_text_models")
def test_a_lemma_a_person_typed_is_never_redone():
    concept_id, _user_id = _setup()
    with Session(engine) as session:
        own = Lemma(concept_id=concept_id, language_code="nl", status="active", source="user",
                    ipa="bɑŋk", description="Mijn eigen woord.")
        session.add(own)
        session.flush()
        session.add(LemmaScript(lemma_id=own.id, script_id=LATIN, text="Bank"))
        session.commit()
        # No version at all: a person's own word, never given the current model's version.
        assert lemma_needing_version(session, concept_id, "nl") is None
        ai = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    with Session(engine) as session:
        assert lemma_needing_version(session, concept_id, "nl") == ai


def _dictionary_lemma(client, headers: dict, user_id: int) -> dict:
    r = client.post("/api/v1/dictionary", headers=headers, json={
        "filter_config": {
            "user_id": user_id, "visible_languages": "nl", "topic_ids": None, "include_without_topic": True,
            "has_images": None, "has_audio": None, "is_complete": None, "search": None,
            "leitner_bins": None, "learning_status": None, "only_own_concepts": True,
        },
        "page": 1, "page_size": 20, "sort_by": "alphabetical",
    })
    assert r.status_code == 200, r.text
    return r.json()["items"][0]["lemmas"][0]


@pytest.mark.usefixtures("two_text_models")
def test_dictionary_shows_the_admins_model_and_search_keeps_the_canonical_text(client):
    concept_id, user_id = _setup(topic=False)
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    with Session(engine) as session:
        store_version(session, lemma_id, NEW, {
            "ipa": "soːfa", "description": "Nieuw.", "entry_kind": "word",
            "scripts": {str(LATIN): "Sofa"},
            "word": {"pos": "noun", "gender": "masculine", "article": "de", "example_sentence": "De sofa."},
        })
        session.commit()
        headers = bearer(session.get(User, user_id))

    newest = _dictionary_lemma(client, headers, user_id)
    assert (newest["translation"], newest["description"]) == ("Sofa", "Nieuw.")
    assert newest["lemma_word"]["gender"] == "masculine"

    admin_puts_first(OLD)
    pinned = _dictionary_lemma(client, headers, user_id)
    assert (pinned["translation"], pinned["description"]) == ("Bank", "Een zitmeubel.")
    assert pinned["lemma_word"]["gender"] == "feminine"


@pytest.mark.usefixtures("two_text_models")
def test_lessons_show_the_admins_model(client, test_user):
    user, headers = test_user
    term = "Bankje"
    with Session(engine) as session:
        learn_in(session, user.id)
        _concept_id, lemma_id = _create_concept_unit(session, user.id, term=term, with_user_lemma_script=False)
        for model, text, description in ((OLD, term, f"{term} description"), (NEW, "Sofa", "Nieuw.")):
            store_version(session, lemma_id, model, {
                "ipa": None, "description": description, "entry_kind": "sentence",
                "scripts": {str(LATIN): text}, "word": None,
            })
        session.commit()

    def learning_lemma() -> dict:
        r = client.post("/api/v1/lessons/generate", headers=headers, json={
            "filter_config": {**FILTER_CONFIG, "only_own_concepts": True, "search": term},  # canonical text
            "language": "en", "native_language": "en", "max_n": 5,
            "include_with_user_lemma": False, "include_without_user_lemma": True,
        })
        assert r.status_code == 200, r.text
        return r.json()["concepts"][0]["learning_lemma"]

    assert (learning_lemma()["translation"], learning_lemma()["description"]) == ("Sofa", "Nieuw.")
    admin_puts_first(OLD)
    assert (learning_lemma()["translation"], learning_lemma()["description"]) == (term, f"{term} description")


@pytest.mark.usefixtures("two_text_models")
def test_regenerating_a_card_in_no_deck_updates_its_lemma_and_keeps_progress():
    concept_id, user_id = _setup(topic=False)
    lemma_id = _generate(concept_id, _llm("bank", "a seat"), NEW)
    with Session(engine) as session:
        session.add(UserLemmaScript(user_id=user_id, lemma_id=lemma_id, script_id=LATIN, leitner_bin=3))
        session.commit()

    # Same term and a new one: both used to delete the lemma first (failing on its rows) or add a second.
    assert _generate(concept_id, _llm("bank", "a long seat"), NEW) == lemma_id
    assert _generate(concept_id, _llm("zetel", "a seat"), NEW) == lemma_id

    with Session(engine) as session:
        lemmas = session.exec(select(Lemma).where(Lemma.concept_id == concept_id, Lemma.language_code == "nl")).all()
        assert [lemma.id for lemma in lemmas] == [lemma_id]
        assert session.exec(select(UserLemmaScript).where(UserLemmaScript.lemma_id == lemma_id)).one().leitner_bin == 3
        assert get_default_script_text_for_lemma(session, lemma_id) == "Zetel"
