"""AI conversation partner API."""
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import AiConversation, AiMessage, Language, User
from app.services.conversation_service.service import resolve_audio_mime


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


def _ensure_en(session: Session) -> None:
    if session.exec(select(Language).where(Language.code == "en")).first() is None:
        session.add(Language(code="en", name="English (British)"))
        session.commit()


def test_conversations_require_auth(client: TestClient):
    response = client.get("/api/v1/conversations", params={"language_code": "en"})
    assert response.status_code in (401, 403)


@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("What did you have for breakfast today?", {"cost_usd": 0, "total_tokens": 10}),
)
@patch(
    "app.services.conversation_service.service.synthesize_assistant_audio",
    return_value=False,
)
def test_create_list_reply_and_foreign_404(
    _tts,
    _gemini,
    client: TestClient,
    test_user,
):
    user, headers = test_user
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
@patch(
    "app.services.conversation_service.service.synthesize_assistant_audio",
    return_value=False,
)
def test_create_conversation_stores_chosen_cefr(
    _tts,
    _gemini,
    client: TestClient,
    test_user,
):
    _, headers = test_user
    with Session(engine) as session:
        _ensure_en(session)

    created = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text", "cefr_level": "A1"},
        headers=headers,
    )
    assert created.status_code == 201, created.text
    assert created.json()["cefr_level"] == "A1"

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
@patch(
    "app.services.conversation_service.service.synthesize_assistant_audio",
    return_value=False,
)
def test_create_conversation_user_opener_skips_kickoff(
    _tts,
    _gemini,
    client: TestClient,
    test_user,
):
    _, headers = test_user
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
    _tts.assert_not_called()

    invalid = client.post(
        "/api/v1/conversations",
        json={"language_code": "en", "modality": "text", "opener": "both"},
        headers=headers,
    )
    assert invalid.status_code == 422


@patch(
    "app.services.conversation_service.service.transcribe_audio_with_gemini",
    return_value="I walked to the market.",
)
@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("The market is lively. What did you buy?", {"cost_usd": 0, "total_tokens": 6}),
)
@patch(
    "app.services.conversation_service.service.synthesize_assistant_audio",
    return_value=True,
)
def test_audio_reply_uses_transcript(
    _tts,
    _gemini,
    _stt,
    client: TestClient,
    test_user,
):
    _, headers = test_user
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
@patch(
    "app.services.conversation_service.service.synthesize_assistant_audio",
    return_value=False,
)
def test_tiny_audio_skips_transcription(
    _tts,
    _gemini,
    _stt,
    client: TestClient,
    test_user,
):
    _, headers = test_user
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


@patch(
    "app.services.conversation_service.service.transcribe_audio_with_gemini",
    return_value="I walked to the market.",
)
@patch(
    "app.services.conversation_service.service.call_gemini_chat",
    return_value=("Hello there.", {"cost_usd": 0, "total_tokens": 4}),
)
@patch(
    "app.services.conversation_service.service.synthesize_assistant_audio",
    return_value=False,
)
def test_wav_upload_uses_wav_mime_for_stt(
    _tts,
    _gemini,
    _stt,
    client: TestClient,
    test_user,
):
    _, headers = test_user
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
