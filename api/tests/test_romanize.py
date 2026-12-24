"""Amharic in Latin letters, computed from its spelling (app.utils.geez_romanize)."""
from app.script_config import COMPUTED_ROMANIZATION, ROMANIZATION, romanization_standard
from app.services.prompt_service import build_lemma_static_user_prefix
from app.services.symbol_service import content
from app.utils.geez_romanize import romanize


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
