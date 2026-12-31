"""Readings: how a card's texts are read in Latin letters, for a learner new to the script."""
import copy

import pytest

from app.llm_config import versions
from app.schemas.course import TheoryCardContent, TheoryExample
from app.services.course_service import readings
from app.services.course_service.card_prompt import (
    SAMPLE_CARD,
    CardNeighbours,
    build_theory_batch_prompt,
    build_theory_card_prompt,
)
from app.services.course_service.card_validate import validate_card_payload
from app.services.course_service.content import CardContentError
from app.models.theory_card import TheoryCard


@pytest.mark.parametrize("native, learning, shows, asked", [
    ("en", "jp", True, "jp"),    # kana do not say where a word ends: the model reads, code respells
    ("en", "ar", True, "ar"),
    ("en", "ko", True, None),    # Hangul gives its reading: computed, never asked
    ("en", "ru", True, None),
    ("uk", "ru", False, None),   # the learner's own script
    ("ar", "fa", False, None),
    ("en", "it", False, None),
    ("jp", "jp", False, None),
])
def test_which_pairs_have_readings(native, learning, shows, asked):
    assert readings.shows_readings(native, learning) is shows
    assert readings.asked_language(native, learning) == asked


@pytest.mark.parametrize("text, reading", [
    ("ねこは ちいさいです。", "Neko wa chiisai desu."),  # a は that ends a word is the particle
    ("は", "wa"),
    ("ねこ", "neko"),
    ("ははは げんきです", "haha wa genki desu"),
    ("がっこうへ いきます。", "Gakkō e ikimasu."),
    ("ほんを よみます", "hon o yomimasu"),
    ("ねこ ___ ちいさいです。", "Neko ___ chiisai desu."),
    ("___ は ねこです。", "___ wa neko desu."),
])
def test_kana_read_without_a_model(text, reading):
    assert readings.computed_reading("jp", text) == reading


def test_a_models_reading_says_where_words_end_and_the_script_spells_them():
    assert readings.computed_reading("jp", "わたしはがくせいです。", hint="watashi wa gakusei desu") == (
        "Watashi wa gakusei desu."
    )
    # Kanji are not read by code: the model's reading stays.
    assert readings.computed_reading("jp", "猫は小さい", hint="neko wa chiisai") is None
    assert readings.stored_readings({"猫は小さい": "neko wa chiisai"}, "jp", ["猫は小さい"]) == {
        "猫は小さい": "neko wa chiisai"
    }


def test_scripts_that_give_their_reading():
    assert readings.computed_reading("ko", "저는 ___ 입니다") == "jeoneun ___ imnida"
    assert readings.computed_reading("ru", "Кошка маленькая.") == "Koshka malenʹkaya."
    assert readings.computed_reading("el", "γάτα") == "gáta"
    assert readings.computed_reading("ru", "the cat") is None   # nothing to read
    assert readings.computed_reading("ar", "قطة") is None       # its vowels are not written


def _content(**kw) -> TheoryCardContent:
    return TheoryCardContent(
        title="wa marks the topic", key="は", rule="Put `は` after the topic.",
        examples=[TheoryExample(text="ねこは ちいさいです。", translation="The cat is small.")], **kw,
    )


def test_the_texts_of_a_card_and_of_a_question():
    content = _content(table={"header": ["Form", "Use"], "rows": [["`は`", "topic"], ["`が`", "subject"]]})
    assert readings.content_texts(content) == ["ねこは ちいさいです。", "は", "が"]
    payload = {
        "choices": [{"id": "a", "text": "ねこは"}, {"id": "b", "text": "after the topic"}], "correct_id": "a",
        "sentence": "ねこ ___ ちいさい。", "correct": "は", "tokens": ["ねこ", "は"],
        "pairs": [{"left": "が", "right": "subject"}],
    }
    assert readings.question_texts("What follows `ねこ`?", "`は` marks it.", payload) == [
        "ねこは", "が", "ねこ", "は", "ねこ ___ ちいさい。",
    ]


def test_shown_readings_prefer_the_stored_one():
    shown = readings.shown_readings({"ねこ": "neko (stored)"}, "jp", ["ねこ", "は", "猫"])
    assert shown == {"ねこ": "neko (stored)", "は": "wa"}


def _card(learning: str) -> TheoryCard:
    return TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=1, step=1,
        name="syntax.particle.wa", cefr="A1", scope="wa marks the topic", example="ねこは",
        catalog_llm_model="m",
    )


def test_the_prompt_asks_for_readings_only_where_the_model_writes_them():
    def prompt(language):
        return build_theory_card_prompt(
            card=_card("jp"), neighbours=CardNeighbours([], []), words=[], native_name="English",
            learning_name="Japanese", reading_language=language,
        )

    asked, plain_prompt = prompt("jp"), prompt(None)
    assert "READINGS" in asked and "Hepburn with macrons" in asked and "{standard}" not in asked
    assert "READINGS" not in plain_prompt
    batch = build_theory_batch_prompt(
        cards=[(_card("jp"), CardNeighbours([], []))], words=[], native_name="English",
        learning_name="Japanese", reading_language="jp",
    )
    assert "READINGS" in batch and "{" not in batch.split("THE CARDS TO WRITE")[1].replace("{\"", "")


def test_versions_tell_a_card_with_readings_from_one_without():
    plain_version, jp = versions.card_version(), versions.card_version("single", "jp")
    assert plain_version != jp and versions.card_version("single", "ar") != jp
    assert versions.prompt_status(jp) == "current"
    # A Japanese card made before readings is outdated; a Latin pair's card is not.
    assert versions.card_prompt_status(plain_version, "jp") == "outdated"
    assert versions.card_prompt_status(plain_version, None) == "current"
    assert versions.card_prompt_status(jp, "jp") == "current"
    assert versions.card_prompt_status(jp, None) == "outdated"
    assert versions.card_prompt_status(None, "jp") == "untracked"


def _payload(**kw) -> dict:
    data = copy.deepcopy(SAMPLE_CARD)
    data["examples"] = [
        {"text": "ねこは ちいさいです。", "translation": "The cat is small."},
        {"text": "いぬは おおきいです。", "translation": "The dog is big."},
    ]
    data["rule"] = "Put `は` after what the sentence is about. It is read wa here, not ha. It never starts a sentence."
    data.update(kw)
    return data


def test_a_cards_readings_are_kept_respelled_and_only_for_its_own_texts():
    valid = validate_card_payload(_payload(readings={
        "ねこは ちいさいです。": "neko wa chiisai desu",
        "`いぬは おおきいです。`": "inu wa ookii desu",
        "は": "wa",
        "not on the card": "x",
    }), "jp")
    assert valid.content.readings == {
        "ねこは ちいさいです。": "Neko wa chiisai desu.",
        "いぬは おおきいです。": "Inu wa ōkii desu.",
        "は": "wa",
    }
    # Not asked (a Latin pair, or a script code reads): nothing is stored.
    assert validate_card_payload(_payload(readings={"は": "wa"})).content.readings == {}


def test_a_card_without_its_examples_readings_is_rejected():
    with pytest.raises(CardContentError) as missing:
        validate_card_payload(_payload(), "jp")
    assert any("readings is missing" in p for p in missing.value.problems)
    with pytest.raises(CardContentError) as partial:
        validate_card_payload(_payload(readings={"ねこは ちいさいです。": "neko wa chiisai desu"}), "jp")
    assert any("いぬは おおきいです。" in p for p in partial.value.problems)


def test_the_api_sends_a_cards_readings_and_its_questions(client):
    from factories import bearer, ensure_lang, make_user
    from sqlmodel import Session

    from app.core.database import engine
    from app.models.models import TheoryQuestion

    with Session(engine) as session:
        for code in ("en", "jp", "it"):
            ensure_lang(session, code)
        user = make_user(session)
        cards = {}
        for learning, text in (("jp", "ねこは ちいさいです。"), ("it", "Il gatto è piccolo.")):
            card = _card(learning)
            card.card_llm_model = "m"
            card.content = {
                "title": "wa", "rule": "Put `は` after the topic.",
                "examples": [{"text": text, "translation": "The cat is small."}],
                # Stored for the whole card; a text without one (は, made before readings) is computed.
                "readings": {"ねこは ちいさいです。": "Neko wa chiisai desu.", "いぬ": "inu"},
            }
            session.add(card)
            session.commit()
            session.refresh(card)
            session.add(TheoryQuestion(
                theory_card_id=card.id, slug="q", type="mcq", kind="theory", prompt="What follows `ねこ`?",
                payload={"choices": [{"id": "a", "text": "いぬ"}, {"id": "b", "text": "after it"}], "correct_id": "a"},
                llm_model="m",
            ))
            session.commit()
            cards[learning] = card.id
        headers = bearer(user)

    client.get("/api/v1/course", params={"native_language": "en", "learning_language": "jp"}, headers=headers)
    body = client.get(f"/api/v1/course/cards/{cards['jp']}", headers=headers).json()
    assert body["content"]["readings"] == {"ねこは ちいさいです。": "Neko wa chiisai desu.", "は": "wa"}
    assert body["question"]["readings"] == {"いぬ": "inu", "ねこ": "neko"}

    # A pair in the learner's own script has none, whatever is stored.
    client.get("/api/v1/course", params={"native_language": "en", "learning_language": "it"}, headers=headers)
    body = client.get(f"/api/v1/course/cards/{cards['it']}", headers=headers).json()
    assert body["content"]["readings"] == {} and body["question"]["readings"] == {}
