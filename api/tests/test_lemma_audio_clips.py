"""Lemma audio keeps a clip per spoken text; a learner hears the clip of the text on their card."""
from unittest.mock import AsyncMock, patch

import pytest
from factories import bearer, ensure_japanese_scripts
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, Lemma, LemmaAudio, LemmaScript, User
from app.schemas.lemma import UpdateLemmaRequest
from app.services import audio_service
from app.services.concept_service.deletion import delete_concept_and_associated_resources
from app.services.lemma_service import audio_clips
from app.services.lemma_service.audio_clips import (
    clip_bytes,
    delete_stale_clips,
    get_clip,
    legacy_asset_path,
    spoken_texts,
    store_clip,
    text_key,
)
from app.services.lemma_service.mutation import update_lemma_for_editor
from app.services.lemma_service.versions import store_version
from tests.test_lemma_versions import (  # noqa: F401 (two_text_models is a fixture)
    LATIN,
    NEW,
    OLD,
    _concept_lemma,
    _generate,
    _llm,
    _setup,
    admin_puts_first,
    two_text_models,
)

ENQUEUE = "app.api.v1.endpoints.lemma_audio.jq.enqueue_lemma_audio_job"


@pytest.fixture
def tts(monkeypatch):
    """Google TTS replaced by a recorder: the clip's bytes are the spoken text."""
    spoken: list[str] = []

    def fake(text: str, language_code: str) -> bytes:
        spoken.append(text)
        return text.encode()

    monkeypatch.setattr(audio_service, "generate_audio_with_google_tts", fake)
    return spoken


def _two_versions() -> tuple[int, int, int]:
    """A lemma the OLD model calls "Bank" and the NEW model "Sofa" (canonical: "Sofa")."""
    concept_id, user_id = _setup()
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    _generate(concept_id, _llm("Sofa", "Een bank om op te zitten."), NEW)
    return concept_id, user_id, lemma_id


def _headers(user_id: int, text_model: str | None = None) -> dict:
    """The user's headers, with the admin's list putting ``text_model`` first (None: newest)."""
    admin_puts_first(text_model)
    with Session(engine) as session:
        return bearer(session.get(User, user_id))


def test_text_key_is_of_the_stripped_text():
    assert text_key("  hola ") == text_key("hola")
    assert text_key("hola") != text_key("Hola")
    assert len(text_key("hola")) == 16


@pytest.mark.usefixtures("client", "two_text_models")
def test_a_clip_per_text_and_the_same_text_keeps_its_clip():
    _, _, lemma_id = _two_versions()
    with Session(engine) as session:
        first = store_clip(session, lemma_id, "Sofa", b"one")
        path, mtime = first.asset_path, first.mtime
        again = store_clip(session, lemma_id, " Sofa ", b"two")
        other = store_clip(session, lemma_id, "Bank", b"three")
        session.commit()
        assert (again.asset_path, again.mtime > mtime) == (path, True)
        assert path == f"/assets/audio/{lemma_id}/{text_key('Sofa')}.mp3" != other.asset_path
        assert len(session.exec(select(LemmaAudio)).all()) == 2
        assert clip_bytes(get_clip(session, lemma_id, "Sofa")) == b"two"
        assert clip_bytes(get_clip(session, lemma_id, "Bank")) == b"three"
        assert session.get(Lemma, lemma_id).audio_mtime == max(again.mtime, other.mtime)


@pytest.mark.usefixtures("two_text_models")
def test_people_get_the_clip_of_the_text_they_see(client):
    concept_id, user_id, lemma_id = _two_versions()
    with Session(engine) as session:
        assert spoken_texts(session, [lemma_id], [NEW, OLD]) == {lemma_id: "Sofa"}
        assert spoken_texts(session, [lemma_id], [OLD]) == {lemma_id: "Bank"}
        sofa = store_clip(session, lemma_id, "Sofa", b"sofa").asset_path
        session.commit()

    newest = _concept_lemma(client, concept_id, _headers(user_id))
    assert newest["translation"] == "Sofa" and sofa in newest["audio_path"]
    pinned = _concept_lemma(client, concept_id, _headers(user_id, OLD))
    assert pinned["translation"] == "Bank" and pinned["audio_path"] is None

    with Session(engine) as session:
        bank = store_clip(session, lemma_id, "Bank", b"bank").asset_path
        session.commit()
    assert bank in _concept_lemma(client, concept_id, _headers(user_id, OLD))["audio_path"]
    assert sofa in _concept_lemma(client, concept_id, _headers(user_id))["audio_path"]


def test_a_lemma_without_versions_and_an_edited_text(client, tts):
    """A user's own card has no versions: its text has its clip, until the text is edited."""
    concept_id, user_id = _setup()
    with Session(engine) as session:
        lemma = Lemma(concept_id=concept_id, language_code="nl", status="active", source="user")
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=LATIN, text="Stoel"))
        session.commit()
        assert audio_service.generate_and_store_lemma_audio(session, lemma) == "Stoel"
        session.commit()
        lemma_id = lemma.id
    headers = _headers(user_id)
    assert _concept_lemma(client, concept_id, headers)["audio_path"]

    with Session(engine) as session:
        edited = update_lemma_for_editor(
            session, lemma_id=lemma_id, current_user=session.get(User, user_id),
            request=UpdateLemmaRequest(translation="Zetel"),
        )
        assert edited.audio_path is None
    assert _concept_lemma(client, concept_id, headers)["audio_path"] is None


@pytest.mark.usefixtures("client")
def test_the_pronunciation_script_is_what_is_spoken(tts):
    with Session(engine) as session:
        ensure_japanese_scripts(session)
        user_id = _setup()[1]
        concept = Concept(user_id=user_id, term="Rain")
        session.add(concept)
        session.flush()
        lemma = Lemma(concept_id=concept.id, language_code="jp", status="active", source="test")
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=12, text="雨"))
        session.add(LemmaScript(lemma_id=lemma.id, script_id=10, text="あめ"))
        session.commit()
        assert spoken_texts(session, [lemma.id]) == {lemma.id: "あめ"}
        audio_service.generate_and_store_lemma_audio(session, lemma)
        assert tts == ["あめ"]
        assert get_clip(session, lemma.id, "あめ") is not None


@pytest.mark.usefixtures("two_text_models")
def test_generate_serves_or_queues_the_clip_of_the_callers_text(client, tts):
    _, user_id, lemma_id = _two_versions()
    with Session(engine) as session:
        store_clip(session, lemma_id, "Sofa", b"sofa")
        session.commit()
    body = {"lemma_id": lemma_id}

    r = client.post("/api/v1/lemma-audio/generate", json=body, headers=_headers(user_id))
    assert (r.status_code, r.content) == (200, b"sofa")

    with patch(ENQUEUE, new=AsyncMock(return_value="job-1")) as enqueue:
        r = client.post("/api/v1/lemma-audio/generate", json=body, headers=_headers(user_id, OLD))
    assert r.status_code == 202
    assert enqueue.call_args.kwargs["text"] == "Bank"

    # The worker makes that clip; the canonical one stays.
    audio_service.generate_and_store_lemma_audio_by_id(lemma_id, None, "Bank")
    assert tts == ["Bank"]
    r = client.post("/api/v1/lemma-audio/generate", json=body, headers=_headers(user_id, OLD))
    assert (r.status_code, r.content) == (200, b"Bank")
    r = client.post("/api/v1/lemma-audio/generate", json=body, headers=_headers(user_id))
    assert r.content == b"sofa"


@pytest.mark.usefixtures("two_text_models")
def test_models_with_the_same_text_share_one_clip(client, tts):
    concept_id, user_id = _setup()
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    with Session(engine) as session:
        store_version(session, lemma_id, NEW, {
            "ipa": "bɑŋk", "description": "Nieuw.", "entry_kind": "word",
            "scripts": {str(LATIN): "Bank"}, "word": None,
        })
        session.commit()
    audio_service.generate_and_store_lemma_audio_by_id(lemma_id)
    for model in (None, OLD):
        r = client.post("/api/v1/lemma-audio/generate", json={"lemma_id": lemma_id}, headers=_headers(user_id, model))
        assert (r.status_code, r.content) == (200, b"Bank")
    assert tts == ["Bank"]


@pytest.mark.usefixtures("client", "two_text_models")
def test_an_editors_term_is_spoken_for_the_text_shown(tts):
    _, _, lemma_id = _two_versions()
    audio_service.generate_and_store_lemma_audio_by_id(lemma_id, "So-fa", "Sofa")
    assert tts == ["So-fa"]
    with Session(engine) as session:
        assert clip_bytes(get_clip(session, lemma_id, "Sofa")) == b"So-fa"
        assert get_clip(session, lemma_id, "So-fa") is None


@pytest.mark.usefixtures("client", "two_text_models")
def test_deleting_a_concept_removes_every_clip():
    concept_id, _ = _setup(topic=False)
    lemma_id = _generate(concept_id, _llm("Bank", "Een zitmeubel."), OLD)
    with Session(engine) as session:
        files = [audio_clips._local_file(store_clip(session, lemma_id, t, b"x").asset_path) for t in ("Bank", "Sofa")]
        legacy = audio_clips._local_file(legacy_asset_path(lemma_id))
        legacy.parent.mkdir(parents=True, exist_ok=True)
        legacy.write_bytes(b"old")
        session.commit()
        assert all(f.exists() for f in files)
        delete_concept_and_associated_resources(session, concept_id)
        session.commit()
        assert not session.exec(select(LemmaAudio)).all()
    assert not any(f.exists() for f in [*files, legacy])


def test_a_word_that_changed_keeps_no_clip_of_the_old_word(two_text_models, tts):  # noqa: F811
    """Made again with another word, a lemma loses the clips that say the old one (not the clip
    of the text it now shows), so the new word is spoken when it is next played."""
    concept_id, _user_id, lemma_id = _two_versions()  # shown: "Sofa"
    with Session(engine) as session:
        store_clip(session, lemma_id, "Bank", b"old")
        store_clip(session, lemma_id, "Sofa", b"shown")
        session.commit()
        assert delete_stale_clips(session, [lemma_id]) == 1
        session.commit()
        assert get_clip(session, lemma_id, "Bank") is None
        kept = get_clip(session, lemma_id, "Sofa")
        assert kept is not None and clip_bytes(kept) == b"shown"
        assert session.get(Lemma, lemma_id).audio_mtime == kept.mtime
        assert delete_stale_clips(session) == 0  # nothing left to remove, over every lemma
    # The newest model makes it again with another word (the job's own save): its clip goes.
    _generate(concept_id, _llm("Zetel", "Een zitmeubel."), NEW)
    with Session(engine) as session:
        assert spoken_texts(session, [lemma_id])[lemma_id] == "Zetel"
        assert delete_stale_clips(session) == 1
        session.commit()
        assert session.exec(select(LemmaAudio).where(LemmaAudio.lemma_id == lemma_id)).all() == []
        assert session.get(Lemma, lemma_id).audio_mtime is None
