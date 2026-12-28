"""A sentence card does not end in a full stop; its clip stays with it."""
import json

import pytest
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, Language, LanguageScript, Lemma, LemmaAudio, LemmaScript, LemmaVersion, Script
from app.services.lemma_service.audio_clips import text_key
from app.services.lemma_service.service import _sanitize_word_script_texts
from app.services.sentence_final_stops import strip_final_stops
from app.utils.text_utils import without_final_stop


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("Avontuur is op zichzelf de moeite waard.", "Avontuur is op zichzelf de moeite waard"),
        ("Kai jos nėra, nešviečia saulė. ", "Kai jos nėra, nešviečia saulė"),
        ("仕事から家に帰ろうとしていただけです。", "仕事から家に帰ろうとしていただけです"),
        ("Գիրքը գանձ չէ։", "Գիրքը գանձ չէ"),
        ("Ik ben het gevaar. Echt waar.", "Ik ben het gevaar. Echt waar"),
        ("Zijn of niet zijn?", "Zijn of niet zijn?"),
        ("Daden, geen woorden!", "Daden, geen woorden!"),
        ("En toch...", "En toch..."),
        ("En toch…", "En toch…"),
        ("Zonder punt", "Zonder punt"),
        (".", "."),
    ],
)
def test_only_one_final_full_stop_goes(text, expected):
    assert (without_final_stop(text) or text) == expected


def test_a_generated_sentence_is_stored_without_its_full_stop_and_a_word_as_it_is():
    texts = {"latin": "Het is goed.", "kana": "よい。"}
    assert _sanitize_word_script_texts(texts, "sentence", None) == {"latin": "Het is goed", "kana": "よい"}
    assert _sanitize_word_script_texts({"latin": "enz."}, "word", {"article": None}) == {"latin": "enz."}


def test_sentence_cards_lose_their_final_full_stop_and_keep_their_clip(test_user):
    user, _ = test_user
    with Session(engine) as session:
        if not session.get(Language, "nl"):
            session.add(Language(code="nl", name="Dutch"))
        script = session.exec(select(Script).where(Script.code == "latin")).first()
        if script is None:
            script = Script(code="latin", name="Latin", type="alphabet")
            session.add(script)
        session.flush()
        if not session.get(LanguageScript, ("nl", script.id)):
            session.add(LanguageScript(language_code="nl", script_id=script.id, is_default=True))
        lemmas = {}
        for kind, text in (("sentences", "Het is goed."), ("sentences", "Is het goed?"), ("words", "enz.")):
            concept = Concept(term=text, user_id=user.id, kind=kind)
            session.add(concept)
            session.flush()
            lemma = Lemma(concept_id=concept.id, language_code="nl")
            session.add(lemma)
            session.flush()
            session.add(LemmaScript(lemma_id=lemma.id, script_id=script.id, text=text))
            session.add(LemmaAudio(lemma_id=lemma.id, text_key=text_key(text), asset_path=f"/assets/audio/{lemma.id}.mp3", mtime=5))
            content = {"ipa": "x", "scripts": {str(script.id): text if kind == "words" else "Het is prima."}}
            session.add(LemmaVersion(lemma_id=lemma.id, model="m", content=json.dumps(content)))
            session.add(LemmaAudio(
                lemma_id=lemma.id, text_key=text_key("Het is prima."), asset_path=f"/assets/audio/{lemma.id}/v.mp3", mtime=5,
            ))
            lemmas[text] = lemma.id
        script_id = script.id
        session.commit()

    with engine.begin() as bind:
        assert strip_final_stops(bind) == (1, 2, 3)
    with Session(engine) as session:
        def shown(text):
            return session.get(LemmaScript, (lemmas[text], script_id)).text

        def version(text):
            return json.loads(session.get(LemmaVersion, (lemmas[text], "m")).content)["scripts"][str(script_id)]

        assert (shown("Het is goed."), shown("Is het goed?"), shown("enz.")) == ("Het is goed", "Is het goed?", "enz.")
        assert (version("Het is goed."), version("Is het goed?"), version("enz.")) == ("Het is prima", "Het is prima", "enz.")
        keys = {clip.text_key for clip in session.exec(select(LemmaAudio).where(LemmaAudio.lemma_id == lemmas["Het is goed."]))}
        assert keys == {text_key("Het is goed"), text_key("Het is prima")}
        assert session.get(LemmaAudio, (lemmas["enz."], text_key("enz."))) is not None
    with engine.begin() as bind:
        assert strip_final_stops(bind) == (0, 0, 0)
