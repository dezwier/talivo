"""Words in Latin letters, computed from their own script (app.utils.romanize)."""
from app.script_config import COMPUTED_ROMANIZATION, ROMANIZATION, romanization_standard
from app.services.prompt_service import build_lemma_static_user_prefix
from app.services.symbol_service import content
from app.utils.romanize.geez import romanize


def test_a_word_is_spelled_sign_by_sign():
    assert romanize("ውሃ") == "wəha"
    assert romanize("ሰላም") == "sälam"  # a last sixth-order sign is a bare consonant
    assert romanize("ጓደኛ") == "gwadänya"  # a consonant said with a w
    assert romanize("ጠዋት") == "t'äwat"  # an ejective
    assert romanize("በዓል") == "bä'al"  # a vowel carrier inside a word
    assert romanize("ሀገር") == "hagär"  # the first order of an h is said a
    assert romanize("ሴት ልጅ።") == "set ləj."


def test_a_hint_settles_doubled_consonants_and_silent_vowels():
    assert romanize("ወንዝ") == "wänəz"
    assert romanize("ወንዝ", hint="Wenz") == "wänz"
    assert romanize("መኖር", hint="Männôr") == "männor"
    assert romanize("ጓደኛ", hint="Gwadeñña") == "gwadännya"
    assert romanize("ውሃ", hint="Wuha") == "wəha"  # whatever vowel the hint heard, it is the sixth order
    assert romanize("ምግብ ቤት", hint="Migib bēt") == "məgəb bet"
    # A hint that cannot be read sign by sign is left aside, not guessed at.
    assert romanize("ቢጫ", hint="Biṭa") == "bich'a"
    assert romanize("ሴት ልጅ", hint="girl") == "set ləj"
    # Its own output read back as a hint gives itself.
    for word, hint in (("ወንዝ", "Wenz"), ("መኖር", "Männôr"), ("እህት", "Əhət")):
        once = romanize(word, hint=hint)
        assert romanize(word, hint=once) == once


def test_other_text_is_not_touched():
    assert romanize("hello") is None and romanize("") is None
    assert romanize("ⶀ") is None  # a sign outside the rows it knows


def test_symbol_cards_and_words_are_spelled_alike():
    for deck in content.decks_for("am"):
        for s in deck.symbols:
            assert romanize(s.symbol) == s.romanization, s.key


def test_the_word_prompt_names_the_standard():
    assert set(COMPUTED_ROMANIZATION) <= set(ROMANIZATION)
    assert romanization_standard("AR") and romanization_standard("fr") is None
    arabic = build_lemma_static_user_prefix(target_language="ar", scripts=[], entry_kind="word")
    assert 'Write "latin_translit" in one romanization' in arabic and "ḥ ṣ ḍ ṭ ẓ" in arabic
    assert "latin_translit" not in build_lemma_static_user_prefix(target_language="fr", scripts=[], entry_kind="word")
    # A language respelled by code is not asked this of the model: its prompt stays as it was.
    for language in COMPUTED_ROMANIZATION:
        assert romanization_standard(language) is None
        prompt = build_lemma_static_user_prefix(target_language=language, scripts=[], entry_kind="word")
        assert "one romanization" not in prompt


def test_words_are_respelled_when_saved_and_by_the_migration():
    import importlib.util
    from pathlib import Path

    from factories import ensure_script, make_user
    from sqlmodel import Session, select

    from app.core.database import engine
    from app.models.models import Concept, Lemma, LemmaScript, Script
    from app.services.lemma_service.script import validate_and_collect_script_texts

    path = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "230_respell_geez_romanization.py"
    spec = importlib.util.spec_from_file_location("migration_230", path)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)

    user = make_user(prefix="geez")
    with Session(engine) as session:
        geez = ensure_script(session, "am", code="geez")
        latin = ensure_script(session, "am", code="latin_translit", is_default=False, learning_order=2)
        # A new word: the model's romanization is respelled, read only for what the spelling lacks.
        texts, default = validate_and_collect_script_texts(
            session, "am", {"scripts": {"geez": "ወንዝ", "latin_translit": "Wenz"}}
        )
        assert texts == {"geez": "ወንዝ", "latin_translit": "Wänz"} and default == "geez"
        texts, _ = validate_and_collect_script_texts(session, "am", {"scripts": {"geez": "ውሃ"}})
        assert texts["latin_translit"] == "Wəha"  # none given: computed all the same

        # Words already there: the migration respells them, once.
        concept = Concept(user_id=user.id, term="river")
        session.add(concept)
        session.flush()
        lemma = Lemma(concept_id=concept.id, language_code="am")
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=geez, text="መኖር"))
        session.add(LemmaScript(lemma_id=lemma.id, script_id=latin, text="Männôr"))
        session.commit()
        assert migration.respell(session.connection()) >= 1
        assert migration.respell(session.connection()) == 0
        session.commit()
        rows = session.exec(
            select(Script.code, LemmaScript.text)
            .join(LemmaScript, LemmaScript.script_id == Script.id)
            .where(LemmaScript.lemma_id == lemma.id)
        ).all()
        assert dict(rows) == {"geez": "መኖር", "latin_translit": "Männor"}


def test_japanese_is_hepburn_from_its_kana():
    from app.utils.romanize import kana

    assert kana.romanize("どうぶつ", hint="Doubutsu", written="動物") == "Dōbutsu"
    assert kana.romanize("おもう", hint="Omou", written="思う") == "Omou"  # a verb's ending, not a long vowel
    assert kana.romanize("おおきい") == "Ōkii" and kana.romanize("しゃわー") == "Shawā"
    assert kana.romanize("まっちゃ") == "Matcha" and kana.romanize("きんえん") == "Kin'en"
    assert kana.romanize("にばんめ", hint="Nibamme") == "Nibanme"
    assert kana.romanize("カバーする", hint="Kābā suru") == "Kabā suru"
    # Where words end and which は is "wa" are read from the romanization the word has.
    assert kana.romanize("こんにちは", hint="Konnichiwa") == "Konnichiwa"
    sentence = kana.romanize("あねとめいはもうあそびにきました。", hint="Ane to mei wa mou asobi ni kimashita.")
    assert sentence == "Ane to mei wa mō asobi ni kimashita."
    assert kana.romanize("がっこうへいく", hint="Gakkou e iku", written="学校へ行く") == "Gakkō e iku"
    # Not kana, or several words whose ends cannot be read: no answer.
    assert kana.romanize("完了") is None
    assert kana.romanize("ほんをよむ", hint="Shomotsu o yomu") is None


def test_korean_is_the_revised_romanization_as_said():
    from app.utils.romanize import hangul

    said = hangul.romanize("독립 좋다 같이 신라 없어요 읽다 한국어 축하합니다 어떻게")
    assert said == "dongnip jota gachi silla eopseoyo ikda hangugeo chukhahamnida eotteoke"
    assert hangul.romanize("입니다") == "imnida" and hangul.romanize("abc") is None


def test_cyrillic_follows_the_standard_of_each_language():
    from app.utils.romanize import cyrillic

    assert cyrillic.romanize("Ёжик ест хлеб", "ru") == "Yozhik yest khleb"
    assert cyrillic.romanize("Понимать", "ru") == "Ponimatʹ"
    assert cyrillic.romanize("Дякую", "uk") == "Dyakuyu" and cyrillic.romanize("Гора", "uk") == "Hora"
    assert cyrillic.romanize("Цётка", "be") == "Tsyotka" and cyrillic.romanize("България", "bg") == "Balgaria"
    assert cyrillic.romanize("Қазақстан", "kk") == "Qazaqstan" and cyrillic.romanize("Үч", "ky") == "Üch"
    assert cyrillic.romanize("Љубов", "mk") == "Ljubov" and cyrillic.romanize("Хлѣбъ", "cu") == "Xlěbŭ"
    assert cyrillic.romanize("Оутроукъ", "cu") == "Utrukŭ"
    assert cyrillic.romanize("Hello", "ru") is None and cyrillic.romanize("Дом", "fr") is None


def test_greek_modern_as_said_and_ancient_by_letter():
    from app.utils.romanize import greek

    assert greek.romanize("Αυτός", "el") == "Aftós" and greek.romanize("Ευρώπη", "el") == "Evrópi"
    assert greek.romanize("Μπορώ", "el") == "Boró" and greek.romanize("άγγελος", "el") == "ángelos"
    assert greek.romanize("Κουζίνα", "el") == "Kouzína" and greek.romanize("παϊδάκι", "el") == "paidáki"
    assert greek.romanize("Ὁ ἄνθρωπος", "ag") == "Ho anthrōpos" and greek.romanize("ῥήτωρ", "ag") == "rhētōr"
    assert greek.romanize("Ἔγχυμα", "ag") == "Enkhyma" and greek.romanize("υἱός", "ag") == "hyios"
    assert greek.romanize("abc", "el") is None


def test_those_languages_are_respelled_when_saved_and_by_the_migration():
    import importlib.util
    from pathlib import Path

    from factories import ensure_script, make_user
    from sqlmodel import Session, select

    from app.core.database import engine
    from app.models.models import Concept, Lemma, LemmaScript, Script
    from app.services.lemma_service.script import validate_and_collect_script_texts

    path = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "231_respell_computed_romanization.py"
    spec = importlib.util.spec_from_file_location("migration_231", path)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)
    assert set(migration.METHODS) | {"am", "ti"} == set(COMPUTED_ROMANIZATION)

    user = make_user(prefix="respell")
    with Session(engine) as session:
        kanji = ensure_script(session, "jp", code="kanji")
        hiragana = ensure_script(session, "jp", code="hiragana", is_default=False, learning_order=2)
        latin = ensure_script(session, "jp", code="latin_translit", is_default=False, learning_order=3)
        hangul = ensure_script(session, "ko", code="hangul")
        ensure_script(session, "ko", code="latin_translit", is_default=False, learning_order=2)
        texts, _ = validate_and_collect_script_texts(
            session, "jp", {"scripts": {"kanji": "動物", "hiragana": "どうぶつ", "latin_translit": "Doubutsu"}}
        )
        assert texts["latin_translit"] == "Dōbutsu"
        texts, _ = validate_and_collect_script_texts(session, "ko", {"scripts": {"hangul": "고맙다", "latin_translit": "Komapta"}})
        assert texts["latin_translit"] == "Gomapda"

        def word(language, rows):
            concept = Concept(user_id=user.id, term=language)
            session.add(concept)
            session.flush()
            lemma = Lemma(concept_id=concept.id, language_code=language)
            session.add(lemma)
            session.flush()
            for script_id, text in rows:
                session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text=text))
            return lemma.id

        long_vowel = word("jp", [(kanji, "成功"), (hiragana, "せいこう"), (latin, "Seikou")])
        unread = word("jp", [(kanji, "お会計をお願いします"), (latin, "O-kaikei o onegaishimasu")])
        korean = word("ko", [(hangul, "있다"), (latin, "Itda")])
        session.commit()
        assert migration.respell(session.connection()) >= 1
        assert migration.respell(session.connection()) == 0
        session.commit()

        def latin_of(lemma_id):
            return session.exec(
                select(LemmaScript.text).join(Script, Script.id == LemmaScript.script_id)
                .where(LemmaScript.lemma_id == lemma_id, Script.code == "latin_translit")
            ).one()

        assert latin_of(long_vowel) == "Seikō"
        assert latin_of(unread) == "O-kaikei o onegaishimasu"  # no kana to read: kept
        assert latin_of(korean) == "Itda"
