"""Chat TTS must not be stored at guessable public /assets/ CDN keys."""
from unittest.mock import MagicMock

from app.core import config
from app.models.models import AiMessage
from app.services.conversation_service import audio_store
from app.services.object_storage import object_key_from_asset_path


def test_private_chat_audio_key_is_stable_and_not_the_message_id():
    key = audio_store.private_chat_audio_object_key(7)
    assert key == audio_store.private_chat_audio_object_key(7)
    assert key.startswith("private/chat/")
    assert key.endswith(".mp3")
    assert key != "private/chat/7.mp3"
    assert not key.endswith("/7.mp3")
    assert audio_store.private_chat_audio_object_key(7) != (
        audio_store.private_chat_audio_object_key(8)
    )
    assert object_key_from_asset_path(key) == key
    assert object_key_from_asset_path(
        audio_store.legacy_public_chat_audio_path(7)
    ) == "assets/chat/7.mp3"


def test_private_chat_audio_key_changes_with_secret(monkeypatch):
    monkeypatch.setattr(config.settings, "secret_key", "alpha-secret")
    first = audio_store.private_chat_audio_object_key(1)
    monkeypatch.setattr(config.settings, "secret_key", "beta-secret")
    second = audio_store.private_chat_audio_object_key(1)
    assert first != second


def test_synthesize_uploads_to_private_key_not_public_assets(monkeypatch):
    monkeypatch.setattr(audio_store, "object_storage_enabled", lambda: True)
    monkeypatch.setattr(audio_store, "language_has_tts_support", lambda _code: True)
    put_paths: list[str] = []

    def _put(path, data, content_type):
        put_paths.append(path)
        assert data == b"mp3"
        assert content_type == "audio/mpeg"

    monkeypatch.setattr(audio_store, "put_public_bytes", _put)
    monkeypatch.setattr(
        audio_store, "generate_audio_with_google_tts", lambda _text, _lang: b"mp3"
    )

    message = AiMessage(
        id=42,
        conversation_id=1,
        role="assistant",
        text="Bonjour",
        modality="voice",
        seq=1,
    )
    session = MagicMock()
    assert audio_store.synthesize_assistant_audio(session, message, "fr") is True
    assert put_paths == [audio_store.private_chat_audio_object_key(42)]
    assert audio_store.legacy_public_chat_audio_path(42) not in put_paths
    assert message.audio_mtime is not None
    session.add.assert_called_once_with(message)
    session.flush.assert_called_once()


def test_delete_message_audio_removes_private_and_legacy_r2_objects(monkeypatch):
    deleted: list[str] = []
    monkeypatch.setattr(audio_store, "object_storage_enabled", lambda: True)
    monkeypatch.setattr(
        audio_store, "delete_object", lambda path: deleted.append(path) or True
    )
    audio_store.delete_message_audio(42)
    assert audio_store.private_chat_audio_object_key(42) in deleted
    assert audio_store.legacy_public_chat_audio_path(42) in deleted


def test_message_audio_bytes_prefers_private_key(monkeypatch):
    monkeypatch.setattr(audio_store, "object_storage_enabled", lambda: True)

    def _get(path):
        if path == audio_store.private_chat_audio_object_key(5):
            return b"private"
        if path == audio_store.legacy_public_chat_audio_path(5):
            return b"legacy"
        return None

    monkeypatch.setattr(audio_store, "get_object_bytes", _get)
    assert audio_store.message_audio_bytes(5) == b"private"


def test_message_audio_bytes_falls_back_to_legacy_public_key(monkeypatch):
    monkeypatch.setattr(audio_store, "object_storage_enabled", lambda: True)

    def _get(path):
        if path == audio_store.legacy_public_chat_audio_path(5):
            return b"legacy"
        return None

    monkeypatch.setattr(audio_store, "get_object_bytes", _get)
    assert audio_store.message_audio_bytes(5) == b"legacy"
