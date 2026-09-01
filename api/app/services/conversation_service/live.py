"""Gemini Live native-audio fast path for major Talks languages.

Turn-based: the phone still uploads a clip over REST. The server opens a short
Live WebSocket, sends the clip, and returns transcripts plus PCM audio. Cascade
STT → LLM → TTS remains the fallback for other languages and any Live failure.
"""
from __future__ import annotations

import asyncio
import base64
import json
import logging
import struct
from dataclasses import dataclass
from typing import Optional

from app.core.config import settings

logger = logging.getLogger(__name__)

LIVE_MODEL = "models/gemini-2.5-flash-native-audio-preview"
LIVE_WS_PATH = (
    "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta"
    ".GenerativeService.BidiGenerateContent"
)
# Conservative subset of Gemini Live native-audio languages, mapped from DB codes.
LIVE_LANGUAGE_CODES = frozenset(
    {
        "en",
        "us",
        "de",
        "es",
        "xl",
        "fr",
        "hi",
        "id",
        "it",
        "ja",
        "jp",
        "ko",
        "nl",
        "nd",
        "pl",
        "pt",
        "br",
        "ru",
        "vi",
        "ar",
        "th",
        "tr",
        "zh",
    }
)
PCM_RATE = 24000
OPEN_TIMEOUT_SECONDS = 8.0
TURN_TIMEOUT_SECONDS = 25.0


@dataclass(frozen=True)
class LiveTurnResult:
    user_transcript: str
    assistant_text: str
    audio_wav: bytes


def language_has_live_support(language_code: str) -> bool:
    return (language_code or "").strip().lower() in LIVE_LANGUAGE_CODES


def pcm16le_to_wav(pcm: bytes, sample_rate: int = PCM_RATE, channels: int = 1) -> bytes:
    """Wrap raw 16-bit little-endian PCM in a WAV header."""
    byte_rate = sample_rate * channels * 2
    block_align = channels * 2
    data_size = len(pcm)
    header = struct.pack(
        "<4sI4s4sIHHIIHH4sI",
        b"RIFF",
        36 + data_size,
        b"WAVE",
        b"fmt ",
        16,
        1,
        channels,
        sample_rate,
        byte_rate,
        block_align,
        16,
        b"data",
        data_size,
    )
    return header + pcm


def try_live_voice_turn(
    *,
    audio_bytes: bytes,
    mime_type: str,
    system_instruction: str,
    history: list[dict[str, str]],
    language_code: str,
) -> Optional[LiveTurnResult]:
    """Return a Live turn, or None to fall back to the cascaded pipeline."""
    if not language_has_live_support(language_code):
        return None
    api_key = (settings.google_gemini_api_key or "").strip()
    if not api_key or not audio_bytes:
        return None

    def _run() -> LiveTurnResult:
        return asyncio.run(
            _live_turn_async(
                api_key=api_key,
                audio_bytes=audio_bytes,
                mime_type=mime_type or "audio/mp4",
                system_instruction=system_instruction,
                history=history,
            )
        )

    try:
        asyncio.get_running_loop()
    except RuntimeError:
        try:
            return _run()
        except Exception:
            logger.exception("Gemini Live turn failed; falling back to cascade")
            return None
    try:
        from concurrent.futures import ThreadPoolExecutor

        with ThreadPoolExecutor(max_workers=1) as pool:
            return pool.submit(_run).result(timeout=TURN_TIMEOUT_SECONDS + OPEN_TIMEOUT_SECONDS + 5)
    except Exception:
        logger.exception("Gemini Live turn failed; falling back to cascade")
        return None


def _history_turns(history: list[dict[str, str]]) -> list[dict]:
    turns: list[dict] = []
    for item in history:
        text = (item.get("text") or "").strip()
        if not text:
            continue
        role = "model" if (item.get("role") or "").strip().lower() == "assistant" else "user"
        turns.append({"role": role, "parts": [{"text": text}]})
    return turns


async def _live_turn_async(
    *,
    api_key: str,
    audio_bytes: bytes,
    mime_type: str,
    system_instruction: str,
    history: list[dict[str, str]],
) -> LiveTurnResult:
    import websockets

    uri = f"{LIVE_WS_PATH}?key={api_key}"
    setup = {
        "setup": {
            "model": LIVE_MODEL,
            "generationConfig": {
                "responseModalities": ["AUDIO"],
                "speechConfig": {
                    "voiceConfig": {
                        "prebuiltVoiceConfig": {"voiceName": "Puck"}
                    }
                },
            },
            "systemInstruction": {"parts": [{"text": system_instruction}]},
            "inputAudioTranscription": {},
            "outputAudioTranscription": {},
        }
    }
    audio_b64 = base64.standard_b64encode(audio_bytes).decode("ascii")
    turns = _history_turns(history)
    turns.append(
        {
            "role": "user",
            "parts": [{"inlineData": {"mimeType": mime_type, "data": audio_b64}}],
        }
    )
    client_content = {"clientContent": {"turns": turns, "turnComplete": True}}

    input_bits: list[str] = []
    output_bits: list[str] = []
    pcm_parts: list[bytes] = []

    async with websockets.connect(
        uri,
        max_size=16_000_000,
        open_timeout=OPEN_TIMEOUT_SECONDS,
    ) as ws:
        await ws.send(json.dumps(setup))
        await asyncio.wait_for(ws.recv(), timeout=OPEN_TIMEOUT_SECONDS)
        await ws.send(json.dumps(client_content))
        while True:
            raw = await asyncio.wait_for(ws.recv(), timeout=TURN_TIMEOUT_SECONDS)
            msg = json.loads(raw)
            server = msg.get("serverContent") or {}
            input_tx = server.get("inputTranscription") or {}
            output_tx = server.get("outputTranscription") or {}
            if input_tx.get("text"):
                input_bits.append(str(input_tx["text"]))
            if output_tx.get("text"):
                output_bits.append(str(output_tx["text"]))
            model_turn = server.get("modelTurn") or {}
            for part in model_turn.get("parts") or []:
                inline = (part or {}).get("inlineData") or {}
                data = inline.get("data")
                if data:
                    pcm_parts.append(base64.standard_b64decode(data))
            if server.get("turnComplete") or server.get("generationComplete"):
                break
            if msg.get("error"):
                raise RuntimeError(str(msg["error"]))

    user_transcript = "".join(input_bits).strip()
    assistant_text = "".join(output_bits).strip()
    pcm = b"".join(pcm_parts)
    if not user_transcript or not pcm:
        raise RuntimeError("Live turn missing transcript or audio")
    if not assistant_text:
        raise RuntimeError("Live turn missing assistant transcript")
    return LiveTurnResult(
        user_transcript=user_transcript,
        assistant_text=assistant_text,
        audio_wav=pcm16le_to_wav(pcm),
    )
