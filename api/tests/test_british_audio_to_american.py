"""British English clips (said by the American voice) go to American lemmas of the same text."""
import pytest
from factories import ensure_lang, ensure_script, make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Concept, Lemma, LemmaScript
from app.services.audio_service import get_language_code_for_tts, get_voice_name_for_language
from app.services.british_audio_to_american import run
from app.services.lemma_service.audio_clips import clip_bytes, get_clip, store_clip

LATIN = 1


def test_british_english_has_a_british_voice():
    assert get_language_code_for_tts("en") == "en-GB"
    assert get_voice_name_for_language("en").startswith("en-GB-")
    assert get_language_code_for_tts("us") == "en-US"


def _lemma(session: Session, concept_id: int, language: str, text: str) -> int:
    lemma = Lemma(concept_id=concept_id, language_code=language, status="active", source="test")
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=LATIN, text=text))
    session.flush()
    return lemma.id


def _concept(session: Session, user_id: int) -> int:
    concept = Concept(user_id=user_id, term="x")
    session.add(concept)
    session.flush()
    return concept.id


@pytest.mark.usefixtures("client")
def test_british_clips_go_to_american_lemmas_then_are_removed():
    with Session(engine) as session:
        ensure_lang(session, "en", "English (British)")
        ensure_lang(session, "us", "English (American)")
        for code in ("en", "us"):
            ensure_script(session, code, script_id=LATIN)
        user = make_user(session, lang_native="en", lang_learning="us")
        dog, colour, bread = (_concept(session, user.id) for _ in range(3))
        dog_gb, dog_us = _lemma(session, dog, "en", "dog"), _lemma(session, dog, "us", "Dog")
        colour_gb, colour_us = _lemma(session, colour, "en", "Colour"), _lemma(session, colour, "us", "Color")
        bread_gb, bread_us = _lemma(session, bread, "en", "Bread"), _lemma(session, bread, "us", "Bread")
        store_clip(session, dog_gb, "dog", b"dog-us-voice")
        store_clip(session, colour_gb, "Colour", b"colour")
        store_clip(session, bread_gb, "Bread", b"bread-old")
        store_clip(session, bread_us, "Bread", b"bread-us")  # already has its own
        session.commit()

    assert run() == {"british_clips": 3, "copies": 1}
    counts = run(apply=True)
    assert counts == {"british_clips": 3, "copies": 1, "copied": 1, "missing": 0, "british_lemmas_cleared": 3}

    with Session(engine) as session:
        assert clip_bytes(get_clip(session, dog_us, "Dog")) == b"dog-us-voice"
        assert session.get(Lemma, dog_us).audio_mtime is not None
        assert clip_bytes(get_clip(session, bread_us, "Bread")) == b"bread-us"
        assert get_clip(session, colour_us, "Color") is None
        for lemma_id, text in ((dog_gb, "dog"), (colour_gb, "Colour"), (bread_gb, "Bread")):
            assert get_clip(session, lemma_id, text) is None
            assert session.get(Lemma, lemma_id).audio_mtime is None

    assert run(apply=True) == {"british_clips": 0, "copies": 0, "copied": 0, "missing": 0, "british_lemmas_cleared": 0}
