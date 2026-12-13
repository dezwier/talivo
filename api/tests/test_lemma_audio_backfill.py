"""Existing clips that may say an outdated text are listed and made again."""
import pytest
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Lemma, LemmaScript
from app.services import audio_service
from app.services.lemma_audio_backfill import outdated_lemma_ids, run
from app.services.lemma_service.audio_clips import clip_bytes, get_clip, store_clip
from tests.test_lemma_versions import LATIN, _setup


def _lemma(session: Session, concept_id: int, text: str, *, audio_mtime: int | None) -> int:
    lemma = Lemma(concept_id=concept_id, language_code="nl", status="active", source="test", audio_mtime=audio_mtime)
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=LATIN, text=text))
    session.flush()
    return lemma.id


@pytest.mark.usefixtures("client")
def test_lemmas_with_audio_but_no_clip_of_their_text_are_made_again(monkeypatch):
    spoken: list[str] = []
    monkeypatch.setattr(
        audio_service, "generate_audio_with_google_tts", lambda text, lang: spoken.append(text) or text.encode()
    )
    concept_id, _ = _setup()
    with Session(engine) as session:
        outdated = _lemma(session, concept_id, "Sofa", audio_mtime=100)  # the migration kept no row
        kept = _lemma(session, concept_id, "Bank", audio_mtime=None)
        store_clip(session, kept, "Bank", b"bank")
        other_text = _lemma(session, concept_id, "Stoel", audio_mtime=None)
        store_clip(session, other_text, "Zetel", b"zetel")  # a clip, but of another text
        _lemma(session, concept_id, "Tafel", audio_mtime=None)  # never had audio
        session.commit()
        assert outdated_lemma_ids(session) == [outdated, other_text]

    assert run() == {"nl": 2, "total": 2}
    assert spoken == []
    assert run(apply=True, limit=1) == {"nl": 1, "made": 1, "total": 1}
    assert run(apply=True) == {"nl": 1, "made": 1, "total": 1}
    assert spoken == ["Sofa", "Stoel"]
    with Session(engine) as session:
        assert clip_bytes(get_clip(session, outdated, "Sofa")) == b"Sofa"
        assert clip_bytes(get_clip(session, kept, "Bank")) == b"bank"
        assert outdated_lemma_ids(session) == []
    assert run() == {"total": 0}
