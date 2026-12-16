"""Sound on a theory card's examples: the clip of one stored example, made once per language and text."""
import pytest
from factories import bearer, ensure_lang, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import ExampleAudio, TheoryCard, UserCourse
from app.services import audio_service
from app.services.course_service import example_audio
from app.services.lemma_service.audio_clips import text_key

CONTENT = {
    "title": "Double consonants",
    "rule": "Hold a double consonant longer.",
    "examples": [
        {"text": "la nonna", "translation": "the grandmother"},
        {"text": "la nona", "translation": "the ninth"},
    ],
    "audio": True,
    "visual": "a grandmother",
}


@pytest.fixture
def tts(monkeypatch):
    """Google TTS replaced by a recorder: the clip's bytes are the spoken text."""
    spoken: list[tuple[str, str]] = []

    def fake(text: str, language_code: str) -> bytes:
        spoken.append((text, language_code))
        return text.encode()

    monkeypatch.setattr(audio_service, "generate_audio_with_google_tts", fake)
    return spoken


def _card(session: Session, *, learning="it", content=CONTENT, generation=1, name="sounds.double.consonants"):
    card = TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=generation, step=1,
        name=name, cefr="A1", scope="s", example="e", catalog_llm_model="m", content=content,
        card_llm_model="m" if content is not None else None,
    )
    session.add(card)
    session.commit()
    session.refresh(card)
    return card


def _setup(learning="it", **card_args):
    with Session(engine) as session:
        ensure_lang(session, "en")
        ensure_lang(session, learning)
        user = make_user(session)
        card = _card(session, learning=learning, **card_args)
        return bearer(user), card.id, user.id


def _ask(client, headers, card_id, index):
    return client.post(f"/api/v1/course/cards/{card_id}/examples/{index}/audio", headers=headers)


def test_the_clip_is_made_once_and_then_reused(client, tts):
    headers, card_id, _ = _setup()
    first = _ask(client, headers, card_id, 0)
    assert first.status_code == 200, first.text
    url = first.json()["url"]
    assert url.startswith(f"/assets/audio/examples/it/{text_key('la nonna')}.mp3?v=")
    again = _ask(client, headers, card_id, 0)
    assert again.status_code == 200 and again.json()["url"] == url
    assert tts == [("la nonna", "it")]
    with Session(engine) as session:
        clip = session.exec(select(ExampleAudio)).one()
        assert (clip.language_code, clip.text_key) == ("it", text_key("la nonna"))
        assert example_audio.clip_bytes(clip) == b"la nonna"


def test_each_example_speaks_only_its_stored_text(client, tts):
    headers, card_id, _ = _setup()
    second = _ask(client, headers, card_id, 1)
    assert second.status_code == 200
    assert tts == [("la nona", "it")]
    assert text_key("la nona") in second.json()["url"]


def test_the_same_sentence_on_another_card_shares_its_clip(client, tts):
    headers, card_id, _ = _setup()
    with Session(engine) as session:
        other_id = _card(session, name="sounds.other.card", content={**CONTENT, "examples": [CONTENT["examples"][0]]}).id
    url = _ask(client, headers, card_id, 0).json()["url"]
    assert _ask(client, headers, other_id, 0).json()["url"] == url
    assert len(tts) == 1


def test_a_regenerated_text_gets_its_own_clip(client, tts):
    headers, card_id, _ = _setup()
    old = _ask(client, headers, card_id, 0).json()["url"]
    with Session(engine) as session:
        card = session.get(TheoryCard, card_id)
        card.content = {**CONTENT, "examples": [{"text": "il nonno", "translation": "the grandfather"}]}
        session.add(card)
        session.commit()
    new = _ask(client, headers, card_id, 0).json()["url"]
    assert new != old and text_key("il nonno") in new
    assert [t for t, _ in tts] == ["la nonna", "il nonno"]


def test_a_wrong_index_is_404(client, tts):
    headers, card_id, _ = _setup()
    assert _ask(client, headers, card_id, 2).status_code == 404
    assert _ask(client, headers, card_id, -1).status_code in (404, 422)
    assert tts == []


def test_a_language_without_tts_is_422(client, tts):
    assert not audio_service.language_has_tts_support("qy")
    headers, card_id, _ = _setup(learning="qy")
    response = _ask(client, headers, card_id, 0)
    assert response.status_code == 422
    assert tts == []


def test_unknown_unmade_or_other_generation_cards_are_404(client, tts):
    headers, card_id, user_id = _setup()
    with Session(engine) as session:
        empty_id = _card(session, name="sounds.empty", content=None).id
        other_id = _card(session, name="sounds.later", generation=2).id
        session.add(UserCourse(user_id=user_id, native_language_code="en", learning_language_code="it", generation=1))
        session.commit()
    assert _ask(client, headers, 99999, 0).status_code == 404
    assert _ask(client, headers, empty_id, 0).status_code == 404
    assert _ask(client, headers, other_id, 0).status_code == 404
    assert _ask(client, headers, card_id, 0).status_code == 200
    assert len(tts) == 1


def test_signed_out_is_refused(client, tts):
    _, card_id, _ = _setup()
    assert _ask(client, {}, card_id, 0).status_code in (401, 403)
    assert tts == []


def test_a_clip_made_meanwhile_by_another_ask_is_kept(client, monkeypatch):
    """The race: another request stores the same clip while this one waits on TTS."""
    headers, card_id, _ = _setup()
    path = example_audio.example_asset_path("it", text_key("la nonna"))

    def racing(text: str, language_code: str) -> bytes:
        with Session(engine) as other:  # its own connection: this one released its own before TTS
            other.add(ExampleAudio(language_code="it", text_key=text_key(text), asset_path=path, mtime=7))
            other.commit()
        return text.encode()

    monkeypatch.setattr(audio_service, "generate_audio_with_google_tts", racing)
    response = _ask(client, headers, card_id, 0)
    assert response.status_code == 200, response.text
    assert response.json()["url"] == f"{path}?v=7"
    with Session(engine) as session:
        assert len(session.exec(select(ExampleAudio)).all()) == 1


def test_the_migration_gives_created_at_a_server_default():
    """Like lemma_audio's: raw SQL and admin inserts need no created_at."""
    from pathlib import Path

    text = (Path(__file__).resolve().parents[2] / "alembic" / "versions" / "210_example_audio.py").read_text()
    assert 'sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now())' in text
