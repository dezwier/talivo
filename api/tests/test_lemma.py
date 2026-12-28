"""Lemma endpoints: GET list, GET by concept id, GET by id."""
import uuid

import pytest
from factories import ensure_japanese_scripts, ensure_lang, ensure_script
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.api.v1.endpoints import lemma_generation
from app.core.database import engine
from app.models.models import (
    Concept,
    ConceptTopic,
    Lemma,
    LemmaScript,
    LemmaWord,
    Script,
    Topic,
)
from app.services import audio_service
from app.services.lemma_service.generation_context import LemmaGenerationContext
from app.services.lemma_service.script import (
    build_lemma_script_payloads,
    build_script_prompt_metadata,
    get_default_script_text_for_lemma,
    get_pronunciation_script_text_for_lemma,
)
from app.services.lemma_service.service import (
    create_or_update_lemma_from_llm_data,
    validate_llm_lemma_data,
)
from app.services.prompt_service import (
    _LEMMA_SOURCE_DELIM,
    build_lemma_static_user_prefix,
    build_lemma_user_prompt,
)


def test_get_lemmas_by_concept_id_not_found_returns_404(client: TestClient, auth_headers: dict):
    """GET /api/v1/lemmas/concept/999999 returns 404 when concept does not exist."""
    response = client.get(
        "/api/v1/lemmas/concept/999999",
        headers=auth_headers,
    )
    assert response.status_code == 404


def test_get_lemmas_by_concept_includes_entry_kind_and_lemma_word(
    client: TestClient,
    test_user,
):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "nl", "Dutch")
        latin_script_id = ensure_script(session, "nl")

        concept = Concept(user_id=user.id, term="huis")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="nl",
            entry_kind="word",
            description="A dwelling.",
            ipa="ɦœys",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.flush()
        session.add(
            LemmaScript(
                lemma_id=lemma.id,
                script_id=latin_script_id,
                text="huis",
            )
        )
        session.add(
            LemmaWord(
                lemma_id=lemma.id,
                pos="noun",
                gender="neuter",
                article="het",
                example_sentence="Het huis is groot.",
            )
        )
        session.commit()

        response = client.get(f"/api/v1/lemmas/concept/{concept.id}", headers=headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
        assert len(data) == 1
        assert data[0]["entry_kind"] == "word"
        assert data[0]["lemma_word"] is not None
        assert data[0]["lemma_word"]["gender"] == "neuter"
        assert data[0]["lemma_word"]["article"] == "het"
        assert data[0]["lemma_word"]["pos"] == "noun"
        assert data[0]["lemma_word"]["example_sentence"] == "Het huis is groot."


def test_generate_ipa_from_phrase_returns_200(client: TestClient, auth_headers: dict, monkeypatch):
    """POST /api/v1/lemma/generate-ipa returns generated IPA (normalized by schema)."""
    def _mock_call_llm_json(prompt: str, system_instruction=None, **_kwargs):
        _ = prompt, system_instruction
        return (
            {"ipa": "/ha.lo/"},
            {
                "prompt_tokens": 10,
                "output_tokens": 5,
                "total_tokens": 15,
                "cost_usd": 0.0001,
                "cost_breakdown_usd": {
                    "input_fresh_usd": 0.00005,
                    "cache_read_usd": 0.0,
                    "output_visible_usd": 0.00005,
                    "thoughts_usd": 0.0,
                    "total_usd": 0.0001,
                },
                "model_name": "mock-model",
                "cached_content_token_count": 0,
                "cache_tokens_details": [],
                "thoughts_token_count": 0,
            },
        )

    monkeypatch.setattr(lemma_generation, "call_llm_json", _mock_call_llm_json)

    response = client.post(
        "/api/v1/lemma/generate-ipa",
        json={"phrase": "hallo", "target_language": "en"},
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    # normalize_ipa() strips common IPA delimiters (e.g. slashes) on the response model.
    assert data["ipa"] == "ha.lo"


def test_generate_ipa_from_phrase_empty_returns_400(client: TestClient, auth_headers: dict):
    """POST /api/v1/lemma/generate-ipa with whitespace phrase returns 400."""
    response = client.post(
        "/api/v1/lemma/generate-ipa",
        json={"phrase": "   ", "target_language": "en"},
        headers=auth_headers,
    )
    assert response.status_code == 400


def test_generate_description_from_phrase_returns_200(client: TestClient, auth_headers: dict, monkeypatch):
    """POST /api/v1/lemma/generate-description returns generated description."""
    def _mock_call_llm_json(prompt: str, system_instruction=None, **_kwargs):
        _ = prompt, system_instruction
        return (
            {"description": "This phrase uses standard declarative word order."},
            {
                "prompt_tokens": 12,
                "output_tokens": 6,
                "total_tokens": 18,
                "cost_usd": 0.0001,
                "cost_breakdown_usd": {
                    "input_fresh_usd": 0.00005,
                    "cache_read_usd": 0.0,
                    "output_visible_usd": 0.00005,
                    "thoughts_usd": 0.0,
                    "total_usd": 0.0001,
                },
                "model_name": "mock-model",
                "cached_content_token_count": 0,
                "cache_tokens_details": [],
                "thoughts_token_count": 0,
            },
        )

    monkeypatch.setattr(lemma_generation, "call_llm_json", _mock_call_llm_json)

    response = client.post(
        "/api/v1/lemma/generate-description",
        json={"phrase": "hallo", "target_language": "en"},
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "word order" in data["description"]


def test_generate_description_from_phrase_empty_returns_400(client: TestClient, auth_headers: dict):
    """POST /api/v1/lemma/generate-description with whitespace phrase returns 400."""
    response = client.post(
        "/api/v1/lemma/generate-description",
        json={"phrase": "   ", "target_language": "en"},
        headers=auth_headers,
    )
    assert response.status_code == 400


def test_lemma_static_prefix_lists_requested_scripts():
    static = build_lemma_static_user_prefix(
        target_language="jp",
        scripts=[
            {"script_code": "kanji", "script_name": "Kanji", "is_default": True},
            {"script_code": "latin_translit", "script_name": "Latin (Transliteration)", "is_default": False},
        ],
        entry_kind="sentence",
    )
    assert '"scripts"' in static
    assert '"script_code": "kanji"' in static
    assert '"script_code": "latin_translit"' in static
    assert 'default script is "kanji"' in static.lower()
    assert "lemma_word" not in static


def test_lemma_user_prompt_static_before_dynamic():
    scripts = [{"script_code": "latin", "script_name": "Latin", "is_default": True}]
    prompt = build_lemma_user_prompt(
        LemmaGenerationContext(term="hello"),
        "jp",
        scripts=scripts,
    )
    static = build_lemma_static_user_prefix(
        target_language="jp",
        scripts=scripts,
        entry_kind="sentence",
    )
    delim_idx = prompt.index(_LEMMA_SOURCE_DELIM)
    assert prompt[:delim_idx] == static
    dynamic = prompt[delim_idx + len(_LEMMA_SOURCE_DELIM) :]
    assert "Phrase: hello" in dynamic
    assert "Translate" in dynamic
    assert "Japanese" in dynamic
    assert '"scripts"' not in dynamic
    assert '"lemma_word"' not in dynamic


def test_lemma_user_prompt_word_includes_lexicon_context():
    context = LemmaGenerationContext(
        term="cat",
        description="a small animal with fur",
        word_type="noun",
        cefr="A1",
        example_sentence="The cat sat on the wall.",
    )
    scripts = [{"script_code": "latin", "script_name": "Latin", "is_default": True}]
    prompt = build_lemma_user_prompt(context, "fr", scripts=scripts)
    static = build_lemma_static_user_prefix(
        target_language="fr",
        scripts=scripts,
        entry_kind="word",
        word_types={"noun"},
    )
    assert prompt.startswith(static)
    assert _LEMMA_SOURCE_DELIM in prompt
    assert '"lemma_word"' in static
    assert "dictionary headword" in static.lower()
    assert "MUST contain the translated headword" in static
    assert "contains the translated headword" in static
    dynamic = prompt.split(_LEMMA_SOURCE_DELIM, 1)[1]
    assert "CEFR level: A1" in dynamic
    assert "Example sentence (English):" in dynamic
    assert "Part of speech: noun" in dynamic
    assert "Definition (English): a small animal with fur" in dynamic
    assert "actual target POS" in static
    assert "Set lemma_word.pos" not in dynamic
    assert "Headword: cat" in dynamic
    assert dynamic.index("Headword: cat") > dynamic.index("Part of speech: noun")
    assert "French" in static and "French" not in dynamic


def test_lemma_user_prompt_word_requires_headword_in_example_without_english_example():
    context = LemmaGenerationContext(term="house", word_type="noun")
    scripts = [{"script_code": "latin", "script_name": "Latin", "is_default": True}]
    prompt = build_lemma_user_prompt(context, "nl", scripts=scripts)
    dynamic = prompt.split(_LEMMA_SOURCE_DELIM, 1)[1]
    assert "Example sentence (English):" not in dynamic
    assert "Dutch (Flemish)" in prompt
    assert "MUST contain the translated headword" in prompt
    assert "separable prefixes" not in prompt


def test_sentence_prompt_excludes_dictionary_rules_even_with_gender_and_articles():
    prompt = build_lemma_user_prompt(
        LemmaGenerationContext(term="The cat is on the wall."),
        "fr",
        scripts=[{"script_code": "latin", "script_name": "Latin", "is_default": True}],
        has_gender=True,
        has_multiple_articles=True,
    )
    assert "including articles and determiners" in prompt
    assert "grammar" in prompt
    assert "lemma_word" not in prompt
    assert "headword" not in prompt
    assert "reflexives" not in prompt


def test_validate_llm_lemma_data_capitalizes_description():
    data = validate_llm_lemma_data(
        {
            "description": "a learner definition",
            "entry_kind": "sentence",
            "scripts": [{"script_code": "latin", "text": "Hallo"}],
        },
        language_code="nl",
    )
    assert data["description"] == "A learner definition"


def test_validate_llm_lemma_data_expected_entry_kind_strips_lemma_word_for_sentence():
    data = validate_llm_lemma_data(
        {
            "description": "grammar note",
            "scripts": [{"script_code": "latin", "text": "..."}],
            "lemma_word": {"pos": "noun", "example_sentence": "x"},
        },
        expected_entry_kind="sentence",
    )
    assert data["entry_kind"] == "sentence"
    assert data["lemma_word"] is None


def test_validate_llm_lemma_data_requires_lemma_word_for_word():
    with pytest.raises(ValueError):
        validate_llm_lemma_data(
            {
                "description": "Grammar explanation.",
                "entry_kind": "word",
                "scripts": [{"script_code": "latin", "text": "dog"}],
            },
            language_code="en",
        )


def test_validate_llm_lemma_data_normalizes_uppercase_gender():
    data = validate_llm_lemma_data(
        {
            "description": "Grammar explanation.",
            "entry_kind": "word",
            "scripts": [{"script_code": "latin", "text": "geld"}],
            "lemma_word": {
                "pos": "Zelfstandig naamwoord",
                "gender": "NEUTER",
                "article": "HET",
                "example_sentence": "Ik heb geld nodig.",
            },
        },
        language_code="nl",
    )
    assert data["lemma_word"]["gender"] == "neuter"
    assert data["lemma_word"]["article"] == "het"
    assert data["lemma_word"]["pos"] == "noun"


def test_create_or_update_lemma_writes_lemma_script_default_text(test_user):
    user, _ = test_user
    with Session(engine) as session:
        ensure_lang(session, "jp", "Japanese")
        ensure_script(session, "jp", script_id=12, code="kanji", type="logographic")
        ensure_script(session, "jp", script_id=2, code="latin_translit", name="Latin (Transliteration)",
                      is_default=False, learning_order=2)

        topic = Topic(name="Grammar")
        session.add(topic)
        session.commit()
        session.refresh(topic)

        concept = Concept(user_id=user.id, term="Hello")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()

        lemma = create_or_update_lemma_from_llm_data(
            session=session,
            concept_id=concept.id,
            language_code="jp",
            llm_data={
                "description": "Short grammatical description.",
                "entry_kind": "word",
                "lemma_word": {
                    "pos": "noun",
                    "gender": None,
                    "article": None,
                    "example_sentence": "犬はここにいます。",
                },
                "scripts": [
                    {"script_code": "kanji", "text": "今日は"},
                    {"script_code": "latin_translit", "text": "konnichi wa"},
                ],
            },
            replace_existing=True,
            updated_by_user_id=user.id,
        )
        assert get_default_script_text_for_lemma(session, lemma.id) == "今日は"
        assert lemma.entry_kind == "word"
        lemma_word = session.get(LemmaWord, lemma.id)
        assert lemma_word is not None
        assert lemma_word.pos == "noun"
        assert lemma_word.example_sentence == "犬はここにいます。"

        updated = create_or_update_lemma_from_llm_data(
            session=session,
            concept_id=concept.id,
            language_code="jp",
            llm_data={
                "description": "Updated grammatical description.",
                "entry_kind": "word",
                "lemma_word": {
                    "pos": "noun",
                    "gender": None,
                    "article": None,
                    "example_sentence": "犬は元気です。",
                },
                "scripts": [
                    {"script_code": "kanji", "text": "明日は"},
                    {"script_code": "latin_translit", "text": "ashita wa"},
                ],
            },
            replace_existing=True,
            updated_by_user_id=user.id,
        )
        assert updated.id == lemma.id
        assert get_default_script_text_for_lemma(session, updated.id) == "明日は"
        updated_word = session.get(LemmaWord, updated.id)
        assert updated_word is not None
        assert updated_word.example_sentence == "犬は元気です。"

        sentence_updated = create_or_update_lemma_from_llm_data(
            session=session,
            concept_id=concept.id,
            language_code="jp",
            llm_data={
                "description": "Sentence grammatical description.",
                "entry_kind": "sentence",
                "lemma_word": None,
                "scripts": [
                    {"script_code": "kanji", "text": "犬は元気です。"},
                    {"script_code": "latin_translit", "text": "inu wa genki desu"},
                ],
            },
            replace_existing=True,
            updated_by_user_id=user.id,
        )
        assert sentence_updated.entry_kind == "sentence"
        assert session.get(LemmaWord, sentence_updated.id) is None

        script_texts = {
            code: text
            for code, text in session.exec(
                select(Script.code, LemmaScript.text)
                .join(LemmaScript, LemmaScript.script_id == Script.id)
                .where(LemmaScript.lemma_id == lemma.id)
            ).all()
        }
        assert script_texts["kanji"] == "犬は元気です"  # a sentence is stored without its final full stop
        assert script_texts["latin_translit"] == "Inu wa genki desu"


def test_create_or_update_lemma_strips_leading_article_from_word_text(test_user):
    user, _ = test_user
    with Session(engine) as session:
        ensure_lang(session, "nl", "Dutch")
        ensure_script(session, "nl")

        topic = Topic(name="Dutch")
        session.add(topic)
        session.commit()
        session.refresh(topic)

        concept = Concept(user_id=user.id, term="House")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()

        lemma = create_or_update_lemma_from_llm_data(
            session=session,
            concept_id=concept.id,
            language_code="nl",
            llm_data={
                "description": "Korte grammaticale uitleg.",
                "entry_kind": "word",
                "lemma_word": {
                    "pos": "noun",
                    "gender": "neuter",
                    "article": "het",
                    "example_sentence": "Het huis is groot.",
                },
                "scripts": [
                    {"script_code": "latin", "text": "het huis"},
                ],
            },
            replace_existing=True,
            updated_by_user_id=user.id,
        )

        assert get_default_script_text_for_lemma(session, lemma.id) == "Huis"
        lemma_word = session.get(LemmaWord, lemma.id)
        assert lemma_word is not None
        assert lemma_word.article == "het"


def test_get_pronunciation_script_text_for_lemma_uses_marked_script(test_user):
    user, _ = test_user
    with Session(engine) as session:
        ensure_japanese_scripts(session)

        concept = Concept(user_id=user.id, term="Rain")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="jp",
            entry_kind="word",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=12, text="雨"))
        session.add(LemmaScript(lemma_id=lemma.id, script_id=10, text="あめ"))
        session.commit()

        assert get_default_script_text_for_lemma(session, lemma.id) == "雨"
        assert get_pronunciation_script_text_for_lemma(session, lemma.id) == "あめ"


def test_generate_and_store_lemma_audio_prefers_pronunciation_and_fallbacks(
    test_user,
    monkeypatch,
    tmp_path,
):
    user, _ = test_user
    spoken_inputs: list[str] = []

    def _mock_generate_audio_with_google_tts(text: str, language_code: str) -> bytes:
        _ = language_code
        spoken_inputs.append(text)
        return b"fake-mp3"

    monkeypatch.setattr(audio_service, "generate_audio_with_google_tts", _mock_generate_audio_with_google_tts)

    with Session(engine) as session:
        ensure_japanese_scripts(session)

        concept = Concept(user_id=user.id, term="Weather")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma_with_pron = Lemma(
            concept_id=concept.id,
            language_code="jp",
            entry_kind="word",
            status="active",
            source="test",
        )
        session.add(lemma_with_pron)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma_with_pron.id, script_id=12, text="雨"))
        session.add(LemmaScript(lemma_id=lemma_with_pron.id, script_id=10, text="あめ"))

        lemma_default_only = Lemma(
            concept_id=concept.id,
            language_code="jp",
            entry_kind="word",
            status="active",
            source="test",
        )
        session.add(lemma_default_only)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma_default_only.id, script_id=12, text="雪"))
        session.commit()

        audio_service.generate_and_store_lemma_audio(session, lemma_with_pron)
        audio_service.generate_and_store_lemma_audio(session, lemma_default_only)
        audio_service.generate_and_store_lemma_audio(
            session,
            lemma_with_pron,
            term_override="override reading",
        )

    assert spoken_inputs[0] == "あめ"
    assert spoken_inputs[1] == "雪"
    assert spoken_inputs[2] == "override reading"


def test_build_lemma_script_payloads_includes_learning_font_size(test_user):
    """script.learning_font_size is exposed on each script_text row for clients."""
    user, _ = test_user
    with Session(engine) as session:
        latin_id = ensure_script(session, "nl")
        latin = session.get(Script, latin_id)
        assert latin is not None
        latin.learning_font_size = 1.25
        session.add(latin)
        session.commit()

        topic = Topic(name="FontSizeTestTopic")
        session.add(topic)
        session.commit()
        session.refresh(topic)

        concept = Concept(user_id=user.id, term="LfsTest")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()

        lemma = Lemma(
            concept_id=concept.id,
            language_code="nl",
            entry_kind="sentence",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)

        session.add(
            LemmaScript(lemma_id=lemma.id, script_id=latin_id, text="hallo")
        )
        session.commit()

        payloads = build_lemma_script_payloads(session, [lemma.id])
        rows = payloads[lemma.id]
        assert any(
            float(r["learning_font_size"]) == 1.25
            for r in rows
            if r["script_code"] == "latin"
        )


def test_build_lemma_script_payloads_excludes_hidden_scripts(test_user):
    """Hidden scripts (show_in_app=false) are stored but omitted from API payloads."""
    user, _ = test_user
    with Session(engine) as session:
        ensure_japanese_scripts(session, romaji=True)

        concept = Concept(user_id=user.id, term="HiddenScriptTest")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="jp",
            entry_kind="word",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=12, text="雨"))
        session.add(LemmaScript(lemma_id=lemma.id, script_id=10, text="あめ"))
        session.add(LemmaScript(lemma_id=lemma.id, script_id=2, text="ame"))
        session.commit()

        payloads = build_lemma_script_payloads(session, [lemma.id])
        codes = {row["script_code"] for row in payloads[lemma.id]}
        assert codes == {"latin_translit", "kanji"}
        assert "hiragana" not in codes

        all_payloads = build_lemma_script_payloads(
            session, [lemma.id], visible_only=False
        )
        all_codes = {row["script_code"] for row in all_payloads[lemma.id]}
        assert "hiragana" in all_codes


def test_build_script_prompt_metadata_includes_hidden_scripts(test_user):
    """Lemma generation prompts include hidden auxiliary scripts like hiragana."""
    with Session(engine) as session:
        ensure_japanese_scripts(session)

        metadata = build_script_prompt_metadata(session, "jp")
        codes = {str(row["script_code"]) for row in metadata}
        assert "kanji" in codes
        assert "hiragana" in codes


def test_create_lemma_uses_concept_word_type_not_sentence_default(
    client: TestClient, test_user
):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        ensure_script(session, "nl")
        concept = Concept(
            user_id=user.id,
            term=f"house_{suffix}",
            word_type="noun",
        )
        session.add(concept)
        session.commit()
        concept_id = concept.id

    response = client.post(
        "/api/v1/lemmas",
        json={
            "concept_id": concept_id,
            "language_code": "nl",
            "translation": "huis",
            "script_texts": [{"script_code": "latin", "text": "huis"}],
        },
        headers=headers,
    )
    assert response.status_code == 201, response.text
    assert response.json()["entry_kind"] == "word"


def test_create_lemma_copies_sibling_entry_kind(client: TestClient, test_user):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        script_id = ensure_script(session, "en")
        ensure_script(session, "nl")
        concept = Concept(user_id=user.id, term=f"cat_{suffix}")
        session.add(concept)
        session.flush()
        en_lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            entry_kind="word",
            status="active",
            source="llm",
        )
        session.add(en_lemma)
        session.flush()
        session.add(
            LemmaScript(
                lemma_id=en_lemma.id,
                script_id=script_id,
                text=f"cat_{suffix}",
            )
        )
        session.commit()
        concept_id = concept.id

    response = client.post(
        "/api/v1/lemmas",
        json={
            "concept_id": concept_id,
            "language_code": "nl",
            "translation": "kat",
            "script_texts": [{"script_code": "latin", "text": "kat"}],
        },
        headers=headers,
    )
    assert response.status_code == 201, response.text
    assert response.json()["entry_kind"] == "word"


@pytest.mark.parametrize(
    "path, body",
    [
        ("/api/v1/lemma/generate-ipa", {"phrase": "hallo", "target_language": "en"}),
        ("/api/v1/lemma/generate-description", {"phrase": "hallo", "target_language": "en"}),
        ("/api/v1/lemma/generate", {"term": "hallo", "target_language": "en"}),
        ("/api/v1/lemmas/generate", {"concept_ids": [1], "languages": ["en"]}),
    ],
)
def test_llm_generation_requires_login(client: TestClient, path: str, body: dict):
    """Generation spends LLM budget: the shipped app key alone is not enough."""
    assert client.post(path, json=body).status_code == 401


def test_lemmas_generate_without_concept_ids_is_422(client: TestClient, auth_headers: dict):
    """The old term-based body is gone; FastAPI validates the request (422, not a 500)."""
    response = client.post("/api/v1/lemmas/generate", json={"term": "bank", "languages": ["fr"]}, headers=auth_headers)
    assert response.status_code == 422
