"""Loading a language's pack order and its word corrections (migration 235, Japanese A1)."""

import json

from factories import ensure_japanese_scripts, ensure_script
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import (
    Concept,
    ConceptTopic,
    GrammarBreakdown,
    Lemma,
    LemmaScript,
    LemmaVersion,
    LemmaWord,
    PackLanguageOrder,
    Topic,
)
from app.services.concept_service.pack_order import pack_positions
from app.services.pack_order_load import apply_corrections, apply_order, read_csv
from app.services.pack_view import pack_links

KANJI, ROMAJI, HIRAGANA = 12, 2, 10


def _pack(session: Session, name: str) -> int:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.commit()
    return int(topic.id)


def _card(session: Session, user_id: int, topic_id: int, position: int, word: str | None) -> int:
    concept = Concept(user_id=user_id, term=f"card{position}-{topic_id}")
    session.add(concept)
    session.flush()
    session.add(ConceptTopic(concept_id=concept.id, topic_id=topic_id, position=position))
    if word is not None:
        lemma = Lemma(concept_id=concept.id, language_code="jp", ipa="old", description="old", status="active", source="test")
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=KANJI, text=word))
        session.add(LemmaScript(lemma_id=lemma.id, script_id=ROMAJI, text="Old"))
        session.add(LemmaScript(lemma_id=lemma.id, script_id=HIRAGANA, text="ふるい"))
        session.add(LemmaWord(lemma_id=lemma.id, pos="noun", example_sentence="古い文。", variant_kind="formal",
                              variant_text="古", details={"plural": "古"}))
    session.commit()
    return int(concept.id)


def _load(function, *args):
    with engine.begin() as bind:
        return function(bind, *args)


def _world(session: Session, user_id: int):
    ensure_script(session, "en", script_id=1)
    ensure_japanese_scripts(session, romaji=True)
    first, second = _pack(session, "A1.1 Vocab"), _pack(session, "A1.2 Vocab")
    a = _card(session, user_id, first, 1, "列車")
    b = _card(session, user_id, second, 1, "水")
    return first, second, a, b


def test_order_gives_places_and_lists_the_packs(test_user):
    user, _ = test_user
    with Session(engine) as session:
        first, second, a, b = _world(session, user.id)
        no_lemma = _card(session, user.id, first, 2, None)
    rows = [
        {"concept_id": str(a), "place": "101"},
        {"concept_id": str(b), "place": "1"},
        {"concept_id": str(no_lemma), "place": "2"},
    ]
    placed, notes = _load(apply_order, "jp", "A1", rows)
    assert placed == 2
    assert notes == [f"card {no_lemma} has no jp lemma: no place"]
    with Session(engine) as session:
        packs = session.exec(select(PackLanguageOrder).order_by(PackLanguageOrder.first_place)).all()
        assert [(p.topic_id, p.band, p.first_place, p.is_last) for p in packs] == [
            (first, "A1", 1, False),
            (second, "A1", 101, True),
        ]
        view = pack_links("jp")
        seen = {tuple(r) for r in session.exec(select(view.c.concept_id, view.c.topic_id, view.c.position)).all()}
        assert seen == {(a, second, 1), (b, first, 1), (no_lemma, second, 101)}

    # A new order replaces the one before it.
    _load(apply_order, "jp", "A1", [{"concept_id": str(a), "place": "5"}])
    with Session(engine) as session:
        assert pack_positions(session, [a, b], "jp") == {a: 5, b: 101}
        assert len(session.exec(select(PackLanguageOrder)).all()) == 2


def test_order_without_packs_writes_nothing(test_user):
    placed, notes = _load(apply_order, "jp", "A1", [{"concept_id": "1", "place": "1"}])
    assert (placed, notes) == (0, ["no A1 packs: order of jp not loaded"])


def test_correction_changes_the_lemma_and_makes_it_hand_typed(test_user):
    user, _ = test_user
    with Session(engine) as session:
        _, _, a, b = _world(session, user.id)
        lemma = session.exec(select(Lemma).where(Lemma.concept_id == a)).one()
        lemma_id = int(lemma.id)
        content = json.dumps({"ipa": "old", "description": "old", "scripts": {str(KANJI): "列車"}})
        session.add(LemmaVersion(lemma_id=lemma_id, model="gpt-test", content=content))
        session.add(GrammarBreakdown(lemma_id=lemma_id, explanation_language_code="en", explanation="{}", model="gpt-test"))
        session.commit()
    row = {
        "concept_id": str(a), "old_text": "列車", "text": "電車", "latin_translit": "Densha", "hiragana": "でんしゃ",
        "ipa": "deɴɕa", "description": "人を運ぶ乗り物。", "example_sentence": "電車が来ました。",
    }
    wrong = {"concept_id": str(b), "old_text": "お湯", "text": "水道水"}

    assert _load(apply_corrections, "jp", [row, wrong]) == (1, [f"card {b}: expected お湯, found 水: left alone"])
    with Session(engine) as session:
        lemma = session.get(Lemma, lemma_id)
        texts = dict(session.exec(select(LemmaScript.script_id, LemmaScript.text).where(LemmaScript.lemma_id == lemma_id)).all())
        assert texts == {KANJI: "電車", ROMAJI: "Densha", HIRAGANA: "でんしゃ"}
        assert (lemma.ipa, lemma.description) == ("deɴɕa", "人を運ぶ乗り物。")
        assert lemma.updated_at is not None
        assert session.get(LemmaWord, lemma_id).example_sentence == "電車が来ました。"
        assert session.exec(select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == lemma_id)).all() == []
        # A hand-typed lemma from now on: no model version left that could show the old word.
        assert session.exec(select(LemmaVersion).where(LemmaVersion.lemma_id == lemma_id)).all() == []
        word = session.get(LemmaWord, lemma_id)
        assert (word.variant_kind, word.variant_text, word.details) == (None, None, None)
        other = session.exec(select(LemmaScript).join(Lemma).where(Lemma.concept_id == b, LemmaScript.script_id == KANJI)).one()
        assert other.text == "水"

    # Again: already corrected, so nothing changes and nothing is reported for it.
    assert _load(apply_corrections, "jp", [row]) == (0, [])


def test_shipped_japanese_a1_files_agree():
    order = read_csv("pack_orders/jp_A1.csv")
    corrections = read_csv("lemma_corrections/jp_A1.csv")
    assert len(order) == 1000
    assert len({row["concept_id"] for row in order}) == 1000
    assert sorted(int(row["place"]) for row in order) == list(range(1, 1001))
    judged = {row["concept_id"]: row for row in order}
    assert len(corrections) == 32
    for row in corrections:
        placed = judged[row["concept_id"]]
        # The order was made for the corrected word.
        assert (placed["japanese"], placed["corrected_from"]) == (row["text"], row["old_text"])
        assert placed["reading"] == row["latin_translit"]
        assert all(row[key].strip() for key in ("hiragana", "ipa", "description", "example_sentence"))
    assert sum(1 for row in order if row["corrected_from"]) == 32


def test_correction_matches_the_word_a_model_version_shows(test_user):
    """The lemma's own text is an older word (夕食); learners see the newest model's (ディナー).
    The correction names the word they see."""
    user, _ = test_user
    with Session(engine) as session:
        first, _, _, _ = _world(session, user.id)
        card = _card(session, user.id, first, 3, "夕食")
        lemma_id = int(session.exec(select(Lemma.id).where(Lemma.concept_id == card)).one())
        for model, word in (("gpt-old", "夕食"), ("gpt-new", "ディナー")):
            session.add(LemmaVersion(lemma_id=lemma_id, model=model, content=json.dumps({"scripts": {str(KANJI): word}})))
        session.commit()
    row = {"concept_id": str(card), "old_text": "ディナー", "text": "晩ご飯", "hiragana": "ばんごはん"}

    assert _load(apply_corrections, "jp", [row]) == (1, [])
    with Session(engine) as session:
        texts = dict(session.exec(select(LemmaScript.script_id, LemmaScript.text).where(LemmaScript.lemma_id == lemma_id)).all())
        assert (texts[KANJI], texts[HIRAGANA]) == ("晩ご飯", "ばんごはん")
        assert session.exec(select(LemmaVersion).where(LemmaVersion.lemma_id == lemma_id)).all() == []
    assert _load(apply_corrections, "jp", [row]) == (0, [])


def test_field_correction_keeps_the_word_its_versions_and_forms(test_user):
    """Only the pronunciation and the example are wrong: they change in the lemma's own rows and
    in every model version; the word, the versions and the generated forms stay."""
    user, _ = test_user
    with Session(engine) as session:
        first, _, a, _ = _world(session, user.id)
        lemma_id = int(session.exec(select(Lemma.id).where(Lemma.concept_id == a)).one())
        for model in ("gpt-old", "gpt-new"):
            content = {"ipa": f"ipa-{model}", "description": "old", "scripts": {str(KANJI): "列車"},
                       "word": {"pos": "noun", "example_sentence": f"ex-{model}"}}
            session.add(LemmaVersion(lemma_id=lemma_id, model=model, content=json.dumps(content)))
        session.add(GrammarBreakdown(lemma_id=lemma_id, explanation_language_code="en", explanation="{}", model="gpt-new"))
        session.commit()
    row = {"concept_id": str(a), "old_text": "列車", "text": "", "ipa": "ɾeɕɕa", "description": "",
           "example_sentence": "列車が来ます。"}

    assert _load(apply_corrections, "jp", [row]) == (1, [])
    with Session(engine) as session:
        lemma = session.get(Lemma, lemma_id)
        assert (lemma.ipa, lemma.description) == ("ɾeɕɕa", "old")
        word = session.get(LemmaWord, lemma_id)
        assert (word.example_sentence, word.variant_text, word.details) == ("列車が来ます。", "古", {"plural": "古"})
        texts = dict(session.exec(select(LemmaScript.script_id, LemmaScript.text).where(LemmaScript.lemma_id == lemma_id)).all())
        assert texts[KANJI] == "列車"
        versions = session.exec(select(LemmaVersion).where(LemmaVersion.lemma_id == lemma_id)).all()
        assert len(versions) == 2
        for version in versions:
            data = json.loads(version.content)
            assert (data["ipa"], data["description"], data["word"]["example_sentence"]) == ("ɾeɕɕa", "old", "列車が来ます。")
        # The description did not change, so the breakdown stays.
        assert len(session.exec(select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == lemma_id)).all()) == 1
    assert _load(apply_corrections, "jp", [row]) == (0, [])


def test_shipped_lithuanian_a1_files_agree():
    corrections = read_csv("lemma_corrections/lt_A1.csv")
    assert len(corrections) == len({row["concept_id"] for row in corrections}) == 207
    new_words = [row for row in corrections if row["text"].strip()]
    assert len(new_words) == 20
    for row in corrections:
        assert row["old_text"].strip()
        assert any(row[key].strip() for key in ("text", "ipa", "description", "example_sentence"))
    for row in new_words:  # a new word comes with its pronunciation and an example
        assert row["text"] != row["old_text"] and row["ipa"].strip() and row["example_sentence"].strip()

    order = read_csv("pack_orders/lt_A1.csv")
    assert len(order) == len({row["concept_id"] for row in order}) == 1000
    assert sorted(int(row["place"]) for row in order) == list(range(1, 1001))
    placed = {row["concept_id"]: row["word"] for row in order}
    for row in new_words:  # the order was made for the corrected word
        assert placed[row["concept_id"]] == row["text"]
    for row in corrections:
        if not row["text"].strip():
            assert placed[row["concept_id"]] == row["old_text"]


def test_shipped_lithuanian_a1_order_after_the_merge():
    order = read_csv("pack_orders/lt_A1_v2.csv")
    assert sorted(int(row["place"]) for row in order) == list(range(1, 1001))
    ids = {row["concept_id"] for row in order}
    assert len(ids) == 1000
    merged = {row["drop_id"] for row in read_csv("concept_merges/catalogue_2026_12_26.csv")}
    assert not ids & merged
    words = {row["concept_id"]: row["word"] for row in order}
    assert words["51144"] == "Geresnis"
    for fix in read_csv("lemma_corrections/lt_A1_new_cards.csv"):
        assert words[fix["concept_id"]] == fix["old_text"]


def test_shipped_japanese_a1_order_after_the_merge():
    order = read_csv("pack_orders/jp_A1_v2.csv")
    assert sorted(int(row["place"]) for row in order) == list(range(1, 1001))
    ids = {row["concept_id"] for row in order}
    merged = {row["drop_id"] for row in read_csv("concept_merges/catalogue_2026_12_26.csv")}
    assert len(ids) == 1000 and not ids & merged
    words = {row["concept_id"]: row["japanese"] for row in order}
    for fix in read_csv("lemma_corrections/jp_A1_after_merge.csv"):
        assert words[fix["concept_id"]] == (fix["text"] or fix["old_text"])


def test_shipped_italian_a1_files_agree():
    order = read_csv("pack_orders/it_A1.csv")
    assert sorted(int(row["place"]) for row in order) == list(range(1, 1001))
    assert len({row["concept_id"] for row in order}) == 1000
    words = {row["concept_id"]: row["word"] for row in order}
    fixes = read_csv("lemma_corrections/it_A1.csv")
    assert len({fix["concept_id"] for fix in fixes}) == len(fixes) == 70
    for fix in fixes:
        assert words[fix["concept_id"]] == (fix["text"] or fix["old_text"])
        if fix["text"]:
            assert fix["ipa"] and fix["example_sentence"]


def test_example_correction_reaches_a_lemma_without_word_details(test_user):
    user, _ = test_user
    with Session(engine) as session:
        _, _, a, _ = _world(session, user.id)
        lemma_id = int(session.exec(select(Lemma).where(Lemma.concept_id == a)).one().id)
        session.delete(session.get(LemmaWord, lemma_id))
        session.commit()
    row = {"concept_id": str(a), "old_text": "列車", "text": "", "example_sentence": "列車が来ました。"}

    assert _load(apply_corrections, "jp", [row]) == (1, [])
    with Session(engine) as session:
        assert session.get(LemmaWord, lemma_id).example_sentence == "列車が来ました。"


def test_shipped_italian_a1_example_file():
    rows = read_csv("lemma_corrections/it_A1_example.csv")
    assert [(row["concept_id"], row["old_text"], row["text"]) for row in rows] == [("50956", "Stare in piedi", "")]
    assert "stare in piedi" in rows[0]["example_sentence"]
