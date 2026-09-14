"""AI conversation partner API."""
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import AiConversation, AiMessage, Language, User
from app.services.conversation_service.service import (
    _partner_system_instruction,
    kickoff_user_text,
    resolve_audio_mime,
)


@pytest.fixture(autouse=True)
def _skip_live_and_tts(monkeypatch):
    monkeypatch.setattr(
        "app.services.conversation_service.turn.try_live_voice_turn",
        lambda **kwargs: None,
    )
    monkeypatch.setattr(
        "app.services.conversation_service.service.synthesize_speech_bytes",
        lambda *args, **kwargs: b"fake-mp3",
    )
    monkeypatch.setattr(
        "app.services.conversation_service.turn.synthesize_speech_bytes",
        lambda *args, **kwargs: b"fake-mp3",
    )
    monkeypatch.setattr(
        "app.services.conversation_service.audio_store.persist_and_stamp_message_audio",
        lambda *args, **kwargs: None,
    )
    monkeypatch.setattr(
        "app.api.v1.endpoints.conversation.persist_and_stamp_message_audio",
        lambda *args, **kwargs: None,
    )
    monkeypatch.setattr(
        "app.services.conversation_service.service.persist_and_stamp_message_audio",
        lambda *args, **kwargs: None,
    )
    monkeypatch.setattr(
        "app.services.conversation_service.turn.persist_and_stamp_message_audio",
        lambda *args, **kwargs: None,
    )


def _other_user_headers(client: TestClient) -> dict:
    with Session(engine) as session:
        user = User(
            username="chat_other",
            email="chat_other@example.com",
            password=User.hash_password("password123"),
            lang_native="en",
            lang_learning="en",
        )
        session.add(user)
        session.commit()
        session.refresh(user)
        token = create_access_token(data={"sub": str(user.id)})
        return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def admin_user(test_user):
    user, headers = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        db_user.is_admin = True
        session.add(db_user)
        session.commit()
        session.refresh(db_user)
        return db_user, headers


def _ensure_en(session: Session) -> None:
    if session.exec(select(Language).where(Language.code == "en")).first() is None:
        session.add(Language(code="en", name="English (British)"))
        session.commit()


def test_conversations_require_auth(client: TestClient):
    response = client.get("/api/v1/conversations", params={"language_code": "en"})
    assert response.status_code in (401, 403)


def test_non_admin_cannot_start_conversation(client: TestClient, test_user):
    _, headers = test_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text"},
        headers=headers,
    )
    assert created.status_code == 403


@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("What did you have for breakfast today?", {"cost_usd": 0, "total_tokens": 10}),
)
def test_create_list_reply_and_foreign_404(
    _gemini,
    client: TestClient,
    admin_user,
):
    user, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)
        db_user = session.get(User, user.id)
        db_user.lang_learning = "en"
        session.add(db_user)
        session.commit()

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    body = created.json()
    assert body["cefr_level"] == "B1"
    assert body["language_code"] == "en"
    assert len(body["messages"]) == 1
    assert body["messages"][0]["role"] == "assistant"
    conversation_id = body["id"]

    listed = client.get(
        "/api/v1/conversations",
        params={"language_code": "en"},
        headers=headers,
    )
    assert listed.status_code == 200
    assert len(listed.json()["items"]) == 1

    _gemini.return_value = (
        "Eggs sound great. Do you cook them at home?",
        {"cost_usd": 0, "total_tokens": 8},
    )
    replied = client.post(
        f"/api/v1/conversations/{conversation_id}/messages",
        json={"text": "I had eggs.", "modality": "text"},
        headers=headers,
    )
    assert replied.status_code == 200, replied.text
    turn = replied.json()
    assert turn["user_message"]["text"] == "I had eggs."
    assert turn["assistant_message"]["role"] == "assistant"
    assert len(turn["conversation"]["messages"]) == 3

    other = _other_user_headers(client)
    foreign = client.get(
        f"/api/v1/conversations/{conversation_id}",
        headers=other,
    )
    assert foreign.status_code == 404


@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("Wie heißt du?", {"cost_usd": 0, "total_tokens": 4}),
)
def test_create_conversation_stores_chosen_cefr(
    _gemini,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text", "cefr_level": "A1"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    assert created.json()["cefr_level"] == "A1"
    kickoff = _gemini.call_args.args[0][0]["text"]
    assert "CEFR A1" in kickoff
    assert "words" in kickoff.lower()
    assert "grammar" in kickoff.lower()
    instruction = _gemini.call_args.args[1]
    assert "Words:" in instruction
    assert "Grammar:" in instruction

    invalid = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text", "cefr_level": "Z9"},
        headers=headers,
    )
    assert invalid.status_code == 422


@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("Wie heißt du?", {"cost_usd": 0, "total_tokens": 4}),
)
def test_create_conversation_user_opener_skips_kickoff(
    _gemini,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text", "opener": "user"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    assert created.json()["messages"] == []
    assert created.json()["title"] is None
    _gemini.assert_not_called()

    invalid = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text", "opener": "both"},
        headers=headers,
    )
    assert invalid.status_code == 422


@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("Shall we order coffee or tea?", {"cost_usd": 0, "total_tokens": 6}),
)
def test_create_conversation_topic_kickoff_and_title(
    _gemini,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={
            "language_code": "en",
            "modality": "text",
            "opener": "agent",
            "topic": "Order at a café",
        },
        headers=headers,
    )
    assert created.status_code == 201, created.text
    assert created.json()["title"] == "Order at a café"
    kickoff = _gemini.call_args.args[0][0]["text"]
    assert "Order at a café" in kickoff
    assert "Invent one original" not in kickoff
    assert "CEFR B1" in kickoff
    instruction = _gemini.call_args.args[1]
    assert "CEFR B1" in instruction
    assert "Words:" in instruction
    assert "Grammar:" in instruction


@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("What did you think of the past tense examples?", {"cost_usd": 0, "total_tokens": 8}),
)
def test_create_conversation_article_context_kickoff(
    _gemini,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={
            "language_code": "en",
            "modality": "text",
            "opener": "agent",
            "topic": "The past tense",
            "context": "The learner just read a lesson titled The past tense. Blurb: How to talk about yesterday.",
        },
        headers=headers,
    )
    assert created.status_code == 201, created.text
    assert created.json()["title"] == "The past tense"
    kickoff = _gemini.call_args.args[0][0]["text"]
    assert "The past tense" in kickoff
    assert "The learner just read a lesson" in kickoff


@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("should not run", {"cost_usd": 0, "total_tokens": 1}),
)
def test_create_conversation_user_opener_seeds_title_from_topic(
    _gemini,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={
            "language_code": "en",
            "modality": "text",
            "opener": "user",
            "topic": "Weekend plans",
        },
        headers=headers,
    )
    assert created.status_code == 201, created.text
    assert created.json()["messages"] == []
    assert created.json()["title"] == "Weekend plans"
    _gemini.assert_not_called()


def test_create_conversation_rejects_overlong_topic(client: TestClient, admin_user):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={
            "language_code": "en",
            "modality": "text",
            "topic": "x" * 121,
        },
        headers=headers,
    )
    assert created.status_code == 422


def test_create_conversation_rejects_overlong_context(client: TestClient, admin_user):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={
            "language_code": "en",
            "modality": "text",
            "context": "y" * 2001,
        },
        headers=headers,
    )
    assert created.status_code == 422


@patch(
    "app.services.conversation_service.service.transcribe_audio_with_gemini",
    return_value="I walked to the market.",
)
@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("The market is lively. What did you buy?", {"cost_usd": 0, "total_tokens": 6}),
)
def test_audio_reply_uses_transcript(
    _gemini,
    _stt,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "voice"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    conversation_id = created.json()["id"]

    audio = client.post(
        f"/api/v1/conversations/{conversation_id}/audio",
        files={"audio": ("clip.m4a", b"x" * 2048, "audio/mp4")},
        headers=headers,
    )
    assert audio.status_code == 200, audio.text
    data = audio.json()
    assert data["user_message"]["text"] == "I walked to the market."
    assert data["user_message"]["modality"] == "voice"
    assert "assistant_message" not in data
    assert len(data["conversation"]["messages"]) == 2

    replied = client.post(
        f"/api/v1/conversations/{conversation_id}/reply",
        json={"modality": "voice"},
        headers=headers,
    )
    assert replied.status_code == 200, replied.text
    reply = replied.json()
    assert reply["assistant_message"]["modality"] == "voice"
    assert reply["assistant_message"]["text"] == "The market is lively. What did you buy?"
    assert len(reply["conversation"]["messages"]) == 3


@patch(
    "app.services.conversation_service.service.transcribe_audio_with_gemini",
    return_value="should not be called",
)
@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("Hello there.", {"cost_usd": 0, "total_tokens": 4}),
)
def test_tiny_audio_skips_transcription(
    _gemini,
    _stt,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "voice"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    conversation_id = created.json()["id"]

    audio = client.post(
        f"/api/v1/conversations/{conversation_id}/audio",
        files={"audio": ("clip.m4a", b"tiny", "audio/mp4")},
        headers=headers,
    )
    assert audio.status_code == 400, audio.text
    _stt.assert_not_called()


def test_resolve_audio_mime_uses_wav_filename_when_type_is_generic():
    assert resolve_audio_mime("application/octet-stream", "speech.wav") == "audio/wav"
    assert resolve_audio_mime("audio/x-wav", "clip.bin") == "audio/wav"
    assert resolve_audio_mime(None, "speech.m4a") == "audio/mp4"
    assert resolve_audio_mime("audio/mp4", "speech.wav") == "audio/mp4"


def test_partner_prompt_asks_for_short_spoken_turns():
    text = _partner_system_instruction("en", "B1")
    assert "1–3 short spoken sentences" in text
    assert "Speak only English" in text


def test_partner_prompt_describes_word_and_grammar_difficulty():
    a1 = _partner_system_instruction("en", "A1")
    assert "CEFR A1" in a1
    assert "Words:" in a1
    assert "Grammar:" in a1
    c2 = _partner_system_instruction("lt", "C2")
    assert "CEFR C2" in c2
    assert "Words:" in c2
    assert "Grammar:" in c2


def test_kickoff_includes_cefr_word_and_grammar_brief():
    free = kickoff_user_text(cefr_level="A1")
    assert "CEFR A1" in free
    assert "words" in free.lower()
    assert "grammar" in free.lower()
    topic = kickoff_user_text("Order at a café", cefr_level="B2")
    assert "Order at a café" in topic
    assert "CEFR B2" in topic
    article = kickoff_user_text(
        "The past tense",
        "The learner just read a lesson titled The past tense.",
        cefr_level="A2",
    )
    assert "CEFR A2" in article
    assert "The learner just read a lesson" in article


@patch(
    "app.services.conversation_service.service.transcribe_audio_with_gemini",
    return_value="I walked to the market.",
)
@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("Hello there.", {"cost_usd": 0, "total_tokens": 4}),
)
def test_wav_upload_uses_wav_mime_for_stt(
    _gemini,
    _stt,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "voice"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    conversation_id = created.json()["id"]

    audio = client.post(
        f"/api/v1/conversations/{conversation_id}/audio",
        files={"audio": ("speech.wav", b"x" * 2048, "application/octet-stream")},
        headers=headers,
    )
    assert audio.status_code == 200, audio.text
    _stt.assert_called_once()
    assert _stt.call_args.kwargs["mime_type"] == "audio/wav"


@patch(
    "app.services.conversation_service.turn.transcribe_audio_with_gemini",
    return_value="I walked to the market.",
)
@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("The market is lively. What did you buy?", {"cost_usd": 0, "total_tokens": 6}),
)
def test_audio_turn_returns_transcript_reply_and_audio(
    _gemini,
    _stt,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "voice", "opener": "user"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    conversation_id = created.json()["id"]

    turned = client.post(
        f"/api/v1/conversations/{conversation_id}/audio-turn",
        files={"audio": ("clip.m4a", b"x" * 2048, "audio/mp4")},
        headers=headers,
    )
    assert turned.status_code == 200, turned.text
    body = turned.json()
    assert body["user_message"]["text"] == "I walked to the market."
    assert body["assistant_message"]["text"] == "The market is lively. What did you buy?"
    assert body["assistant_message"]["audio_base64"]
    assert body["assistant_message"]["audio_mime"] == "audio/mpeg"
    _stt.assert_called_once()
    assert _stt.call_args.kwargs["model_name"] == "gemini-3.1-flash-lite"


@patch(
    "app.services.conversation_service.turn.transcribe_audio_with_gemini",
    return_value="I walked to the market.",
)
@patch(
    "app.services.conversation_service.turn.stream_gemini_chat",
    return_value=iter(["The market is lively. ", "What did you buy?"]),
)
def test_audio_turn_stream_emits_transcript_then_audio_chunks(
    _stream,
    _stt,
    client: TestClient,
    admin_user,
):
    _, headers = admin_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "voice", "opener": "user"},
        headers=headers,
    )
    conversation_id = created.json()["id"]
    headers = {**headers, "Accept": "application/x-ndjson"}
    turned = client.post(
        f"/api/v1/conversations/{conversation_id}/audio-turn",
        files={"audio": ("clip.m4a", b"x" * 2048, "audio/mp4")},
        headers=headers,
    )
    assert turned.status_code == 200, turned.text
    events = [
        __import__("json").loads(line)
        for line in turned.text.strip().split("\n")
        if line.strip()
    ]
    types = [e["type"] for e in events]
    assert types[0] == "transcript"
    assert "audio_chunk" in types
    assert types[-1] == "done"
    assert events[0]["user_message"]["text"] == "I walked to the market."
    assert events[-1]["assistant_message"]["text"]
