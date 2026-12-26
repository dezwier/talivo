"""A clip that does not say its card's word is removed; the card then has no audio until played."""
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, Language, LanguageScript, Lemma, LemmaAudio, LemmaScript, Script
from app.services.audio_removal import remove_clips
from app.services.pack_order_load import read_csv


def test_listed_cards_lose_their_clips_and_others_keep_theirs(test_user):
    user, _ = test_user
    with Session(engine) as session:
        if not session.get(Language, "lt"):
            session.add(Language(code="lt", name="Lithuanian"))
        script = session.exec(select(Script).where(Script.code == "latin")).first()
        if script is None:
            script = Script(code="latin", name="Latin", type="alphabet")
            session.add(script)
        session.flush()
        if not session.get(LanguageScript, ("lt", script.id)):
            session.add(LanguageScript(language_code="lt", script_id=script.id, is_default=True))
        ids = []
        for word in ("Čia", "Ten"):
            concept = Concept(term=word, user_id=user.id)
            session.add(concept)
            session.flush()
            lemma = Lemma(concept_id=concept.id, language_code="lt", audio_mtime=5)
            session.add(lemma)
            session.flush()
            session.add(LemmaScript(lemma_id=lemma.id, script_id=script.id, text=word))
            session.add(LemmaAudio(lemma_id=lemma.id, text_key="k" * 16, asset_path=f"/assets/audio/{lemma.id}.mp3", mtime=5))
            ids.append((concept.id, lemma.id))
        session.commit()
    rows = [{"language": "lt", "concept_id": str(ids[0][0])}, {"language": "jp", "concept_id": str(ids[1][0])}]

    with engine.begin() as bind:
        assert remove_clips(bind, rows) == 1
    with Session(engine) as session:
        assert session.exec(select(LemmaAudio).where(LemmaAudio.lemma_id == ids[0][1])).all() == []
        assert session.get(Lemma, ids[0][1]).audio_mtime is None
        assert len(session.exec(select(LemmaAudio).where(LemmaAudio.lemma_id == ids[1][1])).all()) == 1
        assert session.get(Lemma, ids[1][1]).audio_mtime == 5
    with engine.begin() as bind:
        assert remove_clips(bind, rows) == 0


def test_shipped_removal_list():
    rows = read_csv("audio_removals/a1_2026_12_26.csv")
    assert len(rows) == 37
    assert {row["language"] for row in rows} == {"jp", "lt"}
    assert all(row["concept_id"].isdigit() for row in rows)


def test_shipped_italian_removal_list():
    rows = read_csv("audio_removals/it_a1_2026_12_26.csv")
    assert [(row["language"], row["concept_id"]) for row in rows] == [("it", "50729"), ("it", "50852")]
