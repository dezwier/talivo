"""
Audio service for text-to-speech generation using Google Cloud TTS.
"""
import logging
import os
import base64
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional

from fastapi import HTTPException, status
from google.oauth2 import service_account
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Lemma
from app.utils.assets_utils import ensure_assets_directory
from app.utils.text_utils import strip_emojis

logger = logging.getLogger(__name__)


def get_language_code_for_tts(language_code: str) -> str:
    """
    Map language codes to Google Cloud TTS language codes.
    
    Args:
        language_code: The language code from the database (e.g., 'en', 'fr', 'es')
        
    Returns:
        Google Cloud TTS language code (e.g., 'en-US', 'fr-FR', 'es-ES')
    """
    # Map common language codes to Google Cloud TTS codes
    language_map = {
        'en': 'en-US',
        'fr': 'fr-FR',
        'es': 'es-ES',
        'de': 'de-DE',
        'it': 'it-IT',
        'pt': 'pt-BR',
        'ar': 'ar-XA',  # Arabic
        'ja': 'ja-JP',  # Japanese
        'zh': 'zh-CN',  # Chinese
        'ko': 'ko-KR',  # Korean
        'ru': 'ru-RU',  # Russian
        'nl': 'nl-NL',  # Dutch
        'pl': 'pl-PL',  # Polish
        'tr': 'tr-TR',  # Turkish
        'sv': 'sv-SE',  # Swedish
        'da': 'da-DK',  # Danish
        'no': 'nb-NO',  # Norwegian
        'fi': 'fi-FI',  # Finnish
        'cs': 'cs-CZ',  # Czech
        'hu': 'hu-HU',  # Hungarian
        'ro': 'ro-RO',  # Romanian
        'el': 'el-GR',  # Greek
        'he': 'he-IL',  # Hebrew
        'hi': 'hi-IN',  # Hindi
        'th': 'th-TH',  # Thai
        'vi': 'vi-VN',  # Vietnamese
    }
    
    # Return mapped code or default to en-US
    return language_map.get(language_code.lower(), 'en-US')


def get_voice_name_for_language(language_code: str) -> str:
    """
    Get a suitable voice name for the given language.
    
    Args:
        language_code: The language code from the database
        
    Returns:
        Google Cloud TTS voice name
    """
    # Map language codes to voice names (using neural voices for better quality)
    voice_map = {
        'en': 'en-US-Neural2-D',
        'fr': 'fr-FR-Neural2-D',
        'es': 'es-ES-Neural2-D',
        'de': 'de-DE-Neural2-D',
        'it': 'it-IT-Neural2-F',  # Male voice (Neural2-D doesn't exist for Italian)
        'pt': 'pt-BR-Neural2-D',
        'ar': 'ar-XA-Wavenet-A',
        'ja': 'ja-JP-Neural2-D',
        'zh': 'zh-CN-Neural2-D',
        'ko': 'ko-KR-Neural2-D',
        'ru': 'ru-RU-Neural2-D',
        'nl': 'nl-NL-Neural2-B',  # Male voice (Neural2-D doesn't exist for Dutch)
        'pl': 'pl-PL-Neural2-D',
        'tr': 'tr-TR-Neural2-D',
        'sv': 'sv-SE-Neural2-D',
        'da': 'da-DK-Neural2-D',
        'no': 'nb-NO-Neural2-D',
        'fi': 'fi-FI-Neural2-D',
        'cs': 'cs-CZ-Neural2-D',
        'hu': 'hu-HU-Neural2-D',
        'ro': 'ro-RO-Neural2-D',
        'el': 'el-GR-Neural2-D',
        'he': 'he-IL-Neural2-D',
        'hi': 'hi-IN-Neural2-D',
        'th': 'th-TH-Neural2-D',
        'vi': 'vi-VN-Neural2-D',
    }
    
    # Return mapped voice or default to en-US
    return voice_map.get(language_code.lower(), 'en-US-Neural2-D')


def get_ssml_gender_for_voice(voice_name: str):
    """
    Get the SSML gender that matches the given voice.
    Google Cloud TTS returns 400 if ssml_gender doesn't match the voice's actual gender.
    Neural2-D voices are female (e.g. es-ES-Neural2-D), Neural2-F and Neural2-B are male.
    """
    from google.cloud import texttospeech

    voice_upper = voice_name.upper()
    # Neural2-D voices are female (e.g. es-ES-Neural2-D)
    if "-NEURAL2-D" in voice_upper or voice_upper.endswith("-D"):
        return texttospeech.SsmlVoiceGender.FEMALE
    # Neural2-F and Neural2-B are male
    if "-NEURAL2-F" in voice_upper or "-NEURAL2-B" in voice_upper:
        return texttospeech.SsmlVoiceGender.MALE
    # Wavenet-A is typically female
    if "-WAVENET-A" in voice_upper:
        return texttospeech.SsmlVoiceGender.FEMALE
    # Default: Neural2-D and most -D voices are female
    return texttospeech.SsmlVoiceGender.FEMALE


def _get_tts_client():
    """
    Get a Google Cloud TTS client with proper credentials.
    
    Returns:
        TextToSpeechClient instance
        
    Raises:
        HTTPException: If client initialization fails
    """
    try:
        from google.cloud import texttospeech
    except ImportError:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Google Cloud Text-to-Speech library not installed. Please install it with: pip install google-cloud-texttospeech"
        )
    
    # Google Cloud TTS requires service account credentials via:
    # 1. GOOGLE_APPLICATION_CREDENTIALS environment variable (points to service account JSON file)
    # 2. GOOGLE_APPLICATION_CREDENTIALS_JSON (base64-encoded JSON credentials) - Railway-friendly
    # 3. Application Default Credentials (ADC) if running on GCP/Cloud Run
    # 4. Or credentials passed explicitly to the client
    
    # Try to load credentials from GOOGLE_APPLICATION_CREDENTIALS_JSON
    # (base64-encoded JSON, or raw JSON string)
    credentials_json_env = os.getenv("GOOGLE_APPLICATION_CREDENTIALS_JSON")
    credentials = None

    if credentials_json_env:
        credentials_dict = None
        try:
            # Try base64-decode first (Railway / env-friendly)
            credentials_json = base64.b64decode(credentials_json_env).decode("utf-8")
            credentials_dict = json.loads(credentials_json)
        except (ValueError, UnicodeDecodeError):
            # Not valid base64 or not UTF-8: try as raw JSON string
            try:
                credentials_dict = json.loads(credentials_json_env)
            except json.JSONDecodeError:
                pass
        except Exception:
            pass
        if credentials_dict:
            try:
                credentials = service_account.Credentials.from_service_account_info(credentials_dict)
                logger.info("Loaded credentials from GOOGLE_APPLICATION_CREDENTIALS_JSON")
            except Exception as e:
                logger.warning("Invalid GOOGLE_APPLICATION_CREDENTIALS_JSON content: %s", e)
        else:
            logger.warning(
                "GOOGLE_APPLICATION_CREDENTIALS_JSON set but could not decode (use base64-encoded JSON or raw JSON string)."
            )

    # If no JSON credentials, check GOOGLE_APPLICATION_CREDENTIALS file path
    creds_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS")
    if not credentials and creds_path:
        if os.path.isfile(creds_path):
            try:
                credentials = service_account.Credentials.from_service_account_file(creds_path)
                logger.info("Loaded credentials from GOOGLE_APPLICATION_CREDENTIALS file")
            except Exception as e:
                logger.warning("Failed to load credentials from file %s: %s", creds_path, e)
        else:
            logger.warning(
                "GOOGLE_APPLICATION_CREDENTIALS=%s is not a file or does not exist; ignoring.",
                creds_path,
            )

    if not credentials and not creds_path:
        logger.warning("No TTS credentials; attempting Application Default Credentials.")

    try:
        if credentials:
            return texttospeech.TextToSpeechClient(credentials=credentials)
        return texttospeech.TextToSpeechClient()
    except Exception as e:
        error_detail = str(e)
        logger.error(f"Failed to initialize TTS client: {error_detail}")
        if "credentials" in error_detail.lower() or "authentication" in error_detail.lower():
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Google Cloud Text-to-Speech authentication failed. Please set GOOGLE_APPLICATION_CREDENTIALS environment variable or configure Application Default Credentials."
            )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to initialize TTS client: {error_detail}"
        )


def generate_audio_with_google_tts(text: str, language_code: str) -> bytes:
    """
    Generate audio using Google Cloud Text-to-Speech API.
    
    Note: Google Cloud TTS requires service account credentials.
    Set GOOGLE_APPLICATION_CREDENTIALS environment variable to point to your
    service account JSON file, or configure Application Default Credentials.
    
    Args:
        text: The text to convert to speech
        language_code: The language code (e.g., 'en', 'fr', 'es')
        
    Returns:
        Audio bytes (MP3 format)
        
    Raises:
        HTTPException: If audio generation fails
    """
    try:
        from google.cloud import texttospeech
    except ImportError:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Google Cloud Text-to-Speech library not installed. Please install it with: pip install google-cloud-texttospeech"
        )
    
    try:
        client = _get_tts_client()
        
        # Get language and voice settings
        tts_language_code = get_language_code_for_tts(language_code)
        voice_name = get_voice_name_for_language(language_code)
        
        # Configure the synthesis input
        synthesis_input = texttospeech.SynthesisInput(text=text)
        
        # Configure the voice (ssml_gender must match the voice's actual gender or API returns 400)
        ssml_gender = get_ssml_gender_for_voice(voice_name)
        voice = texttospeech.VoiceSelectionParams(
            language_code=tts_language_code,
            name=voice_name,
            ssml_gender=ssml_gender
        )
        
        # Configure the audio output
        audio_config = texttospeech.AudioConfig(
            audio_encoding=texttospeech.AudioEncoding.MP3,
            speaking_rate=1.0,  # Normal speed
            pitch=0.0,  # Normal pitch
            volume_gain_db=0.0  # Normal volume
        )
        
        # Perform the text-to-speech request
        logger.info(f"Generating audio for text: '{text[:50]}...' in language {tts_language_code} with voice {voice_name}")
        response = client.synthesize_speech(
            input=synthesis_input,
            voice=voice,
            audio_config=audio_config
        )
        
        # Return the audio content
        return response.audio_content
        
    except HTTPException:
        raise
    except Exception as e:
        error_detail = str(e)
        logger.error(f"Failed to generate audio with Google Cloud TTS: {error_detail}")
        
        # Provide helpful error messages
        if "credentials" in error_detail.lower() or "authentication" in error_detail.lower():
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Google Cloud Text-to-Speech authentication failed. Please set GOOGLE_APPLICATION_CREDENTIALS environment variable or configure Application Default Credentials."
            )
        else:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Failed to generate audio: {error_detail}"
            )


def get_audio_file_path(lemma_id: int) -> Path:
    """
    Get the file path for a lemma's audio file.
    
    Args:
        lemma_id: The lemma ID
        
    Returns:
        Path to the audio file
    """
    assets_dir = ensure_assets_directory(subdirectories=["audio"])
    audio_dir = assets_dir / "audio"
    return audio_dir / f"{lemma_id}.mp3"


def get_audio_file_path_from_url(audio_url: str) -> Optional[Path]:
    """
    Get the file path from an audio URL.
    
    Args:
        audio_url: The audio URL (e.g., "/assets/audio/123.mp3")
        
    Returns:
        Path to the audio file, or None if URL format is not supported
    """
    if not audio_url or not audio_url.startswith("/assets/audio/"):
        return None
    
    audio_filename = audio_url.replace("/assets/audio/", "")
    assets_dir = ensure_assets_directory(subdirectories=["audio"])
    audio_dir = assets_dir / "audio"
    return audio_dir / audio_filename


def generate_and_store_lemma_audio(
    session: Session,
    lemma: Lemma,
    term_override: Optional[str] = None,
) -> None:
    """
    Generate TTS audio for a lemma and store it, updating the lemma's audio_url.
    Uses lemma.term and lemma.language_code (or term_override for TTS text when provided).
    Safe to call after lemma is committed.
    """
    term = (term_override if term_override is not None else (lemma.term or "")).strip()
    if not term:
        logger.warning("Skipping audio for lemma %s: no term", lemma.id)
        return
    text_to_speak = strip_emojis(term)
    if not text_to_speak:
        logger.warning("Skipping audio for lemma %s: no speakable text after stripping emojis", lemma.id)
        return
    language_code = lemma.language_code or ""
    if not language_code:
        logger.warning("Skipping audio for lemma %s: no language_code", lemma.id)
        return
    try:
        audio_bytes = generate_audio_with_google_tts(text_to_speak, language_code)
    except HTTPException:
        raise
    except Exception as e:
        logger.error("Failed to generate audio for lemma %s: %s", lemma.id, e)
        raise
    audio_path = get_audio_file_path(lemma.id)
    try:
        with open(audio_path, "wb") as f:
            f.write(audio_bytes)
        logger.info("Saved audio file to: %s", audio_path)
    except Exception as e:
        logger.error("Failed to save audio file for lemma %s: %s", lemma.id, e)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save audio file: {str(e)}",
        )
    audio_url = f"/assets/audio/{audio_path.name}"
    if lemma.audio_url and lemma.audio_url != audio_url:
        existing_audio_path = get_audio_file_path_from_url(lemma.audio_url)
        if existing_audio_path and existing_audio_path.exists() and existing_audio_path != audio_path:
            try:
                existing_audio_path.unlink()
                logger.info("Removed old audio file: %s", existing_audio_path)
            except Exception as e:
                logger.warning("Failed to remove old audio file %s: %s", existing_audio_path, e)
    lemma.audio_url = audio_url
    lemma.updated_at = datetime.now(timezone.utc)
    session.add(lemma)
    session.commit()
    session.refresh(lemma)


def generate_and_store_lemma_audio_by_id(lemma_id: int) -> None:
    """
    Load lemma by id, then generate and store TTS audio. Used from background jobs
    (e.g. after lemma generation) where no session is available.
    """
    with Session(engine) as session:
        lemma = session.get(Lemma, lemma_id)
        if not lemma:
            logger.warning("Lemma %s not found, skipping audio generation", lemma_id)
            return
        generate_and_store_lemma_audio(session, lemma)

