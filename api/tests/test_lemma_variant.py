"""A word lemma's second form (lemma_word.variant_kind / variant_text): prompt, validation, storage, API."""
from factories import ensure_lang, ensure_script
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Concept, LemmaWord
from app.services.lemma_service.service import (
    create_or_update_lemma_from_llm_data,
    validate_llm_lemma_data,
)
from app.services.prompt_service import build_lemma_static_user_prefix


def _word(text: str, variant) -> dict:
    return {
        "description": "Asmuo, kuris moko.",
        "entry_kind": "word",
        "scripts": [{"script_code": "latin", "text": text}],
        "lemma_word": {"pos": "noun", "gender": "masculine", "example_sentence": "Mokytojas moko.", "variant": variant},
    }


def test_word_prompt_asks_for_the_four_variant_kinds():
    prefix = build_lemma_static_user_prefix(
        target_language="lt",
        scripts=[{"script_code": "latin", "script_name": "Latin", "is_default": True, "script_type": "alphabet"}],
        entry_kind="word",
    )
    assert '"variant": {"kind": "feminine | perfective | formal | vehicle"' in prefix
    assert "lemma_word.variant: null unless" in prefix


def test_sentence_prompt_has_no_variant():
    prefix = build_lemma_static_user_prefix(
        target_language="lt",
        scripts=[{"script_code": "latin", "script_name": "Latin", "is_default": True, "script_type": "alphabet"}],
        entry_kind="sentence",
    )
    assert "variant" not in prefix


def test_validate_keeps_a_known_variant():
    data = validate_llm_lemma_data(_word("mokytojas", {"kind": "Feminine", "text": " mokytoja "}), language_code="lt")
    assert data["lemma_word"]["variant_kind"] == "feminine"
    assert data["lemma_word"]["variant_text"] == "mokytoja"


def test_validate_drops_unusable_variants_without_failing():
    for variant in (
        None,
        "mokytoja",
        {"kind": "synonym", "text": "pedagogas"},
        {"kind": "feminine", "text": ""},
        {"kind": "feminine", "text": "Mokytojas"},
        {"kind": "feminine"},
    ):
        data = validate_llm_lemma_data(_word("mokytojas", variant), language_code="lt")
        assert data["lemma_word"]["variant_kind"] is None, variant
        assert data["lemma_word"]["variant_text"] is None, variant


def test_variant_is_stored_and_returned(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "lt", "Lithuanian")
        ensure_script(session, "lt")
        concept = Concept(user_id=user.id, term="go", word_type="verb")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        llm_data = validate_llm_lemma_data(
            {
                "description": "Judėti pėsčiomis.",
                "entry_kind": "word",
                "scripts": [{"script_code": "latin", "text": "eiti"}],
                "lemma_word": {
                    "pos": "verb",
                    "details": {"past_3": "ėjo", "present_3": "eina"},
                    "example_sentence": "Aš einu namo.",
                    "variant": {"kind": "vehicle", "text": "važiuoti"},
                },
            },
            language_code="lt",
        )
        lemma = create_or_update_lemma_from_llm_data(
            session=session,
            concept_id=concept.id,
            language_code="lt",
            llm_data=llm_data,
            replace_existing=True,
            updated_by_user_id=user.id,
        )
        word = session.get(LemmaWord, lemma.id)
        assert list(word.details.values()) == ["eina", "ėjo"]
        assert (word.variant_kind, word.variant_text) == ("vehicle", "važiuoti")
        concept_id = concept.id

    response = client.get(f"/api/v1/lemmas/concept/{concept_id}", headers=headers)
    assert response.status_code == 200
    lemma_word = response.json()[0]["lemma_word"]
    assert lemma_word["variant_kind"] == "vehicle"
    assert lemma_word["variant_text"] == "važiuoti"
    assert lemma_word["details"] == {"present_3": "eina", "past_3": "ėjo"}


def test_language_specific_details_are_word_only():
    for code, kind in [("lt", "word"), ("lt", "sentence"), ("fr", "word")]:
        prompt = build_lemma_static_user_prefix(target_language=code, scripts=[], entry_kind=kind)
        assert ("present_3" in prompt and "past_3" in prompt) == (code == "lt" and kind == "word")

    payload = _word("eiti", None)
    word = payload["lemma_word"]
    word["details"] = {"present_3": "eina", "past_3": "ėjo"}
    assert validate_llm_lemma_data(payload, "lt")["lemma_word"]["details"] is None
    word["pos"] = "verb"
    assert validate_llm_lemma_data(payload, "fr")["lemma_word"]["details"] is None
    for invalid in [None, "eina", {"past_3": "ėjo"}, {"present_3": " ", "past_3": "ėjo"}]:
        word["details"] = invalid
        assert validate_llm_lemma_data(payload, "lt")["lemma_word"]["details"] is None


def test_details_follow_the_displayed_headword_on_rerun():
    from app.services.lemma_service.versions import overlay

    details = {"present_3": "eina", "past_3": "ėjo"}
    old = {"entry_kind": "word", "scripts": {"1": "Eiti"}, "word": {"pos": "verb"}}
    new = {**old, "word": {"pos": "verb", "details": details}}
    assert overlay(old, [new], new)["word"]["details"] == details
    assert overlay(new, [old], old)["word"]["details"] is None
    edited = {**old, "scripts": {"1": "Bėgti"}}
    assert "details" not in overlay(edited, [old, new], new).get("word", {})
