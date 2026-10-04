"""
Audio service for text-to-speech generation using Google Cloud TTS.
"""
import logging
import os
import base64
import json
from pathlib import Path
from typing import Optional, Set
import time

from google.oauth2 import service_account
from sqlmodel import Session, select

from google.oauth2 import service_account
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Lemma
from app.services.lemma_service.script import (
    get_default_script_text_for_lemma,
    get_pronunciation_script_text_for_lemma,
)
from app.core.exceptions import AuthorizationError, InfrastructureError, ValidationError
from app.services.object_storage import (
    asset_path_from_url,
    get_object_bytes,
    object_exists,
    object_storage_enabled,
    public_asset_url,
    put_public_bytes,
)
from app.utils.assets_utils import ensure_assets_directory
from app.utils.text_utils import strip_emojis

logger = logging.getLogger(__name__)

# DB language codes with Google Cloud TTS locale + voice configured (no en-US fallback).
TTS_LOCALE_BY_LANGUAGE: dict[str, str] = {
    'en': 'en-US',
    'us': 'en-US',
    'fr': 'fr-FR',
    'es': 'es-ES',
    'xl': 'es-US',
    'de': 'de-DE',
    'it': 'it-IT',
    'pt': 'pt-PT',
    'br': 'pt-BR',
    'ar': 'ar-XA',
    'eg': 'ar-XA',
    'pd': 'ar-XA',
    'sh': 'ar-XA',
    'ma': 'ar-XA',
    'ae': 'ar-XA',
    'ja': 'ja-JP',
    'jp': 'ja-JP',
    'zh': 'zh-CN',
    'ko': 'ko-KR',
    'ru': 'ru-RU',
    'nl': 'nl-NL',
    'nd': 'nl-NL',
    'pl': 'pl-PL',
    'tr': 'tr-TR',
    'sv': 'sv-SE',
    'da': 'da-DK',
    'no': 'nb-NO',
    'fi': 'fi-FI',
    'cs': 'cs-CZ',
    'hu': 'hu-HU',
    'ro': 'ro-RO',
    'el': 'el-GR',
    'he': 'he-IL',
    'hi': 'hi-IN',
    'is': 'is-IS',
    'th': 'th-TH',
    'uk': 'uk-UA',
    'vi': 'vi-VN',
    'lt': 'lt-LT',
    'lv': 'lv-LV',
    'ee': 'et-EE',
    'id': 'id-ID',
    'bn': 'bn-IN',
    'ur': 'ur-PK',
    'fa': 'fa-IR',
    'sw': 'sw-KE',
    'te': 'te-IN',
    'mr': 'mr-IN',
    'ta': 'ta-IN',
    'tl': 'fil-PH',
    'ms': 'ms-MY',
    'gu': 'gu-IN',
    'ca': 'ca-ES',
    'hk': 'yue-HK',
    'pa': 'pa-IN',
    'my': 'my-MM',
    'km': 'km-KH',
    'ne': 'ne-NP',
    'af': 'af-ZA',
    'si': 'si-LK',
    'hr': 'hr-HR',
    'bg': 'bg-BG',
    'sk': 'sk-SK',
    'sl': 'sl-SI',
    'sq': 'sq-AL',
    'am': 'am-ET',
    'ha': 'ha-NG',
    'yo': 'yo-NG',
    'ig': 'ig-NG',
    'om': 'om-ET',
    'so': 'so-SO',
    'mg': 'mg-MG',
    'zu': 'zu-ZA',
    'xh': 'xh-ZA',
    'ti': 'ti-ET',
    'jv': 'jv-ID',
    'mn': 'mn-MN',
    'sr': 'sr-RS',
    'bs': 'bs-BA',
    'ga': 'ga-IE',
    'kn': 'kn-IN',
    'ml': 'ml-IN',
    'or': 'or-IN',
    'lo': 'lo-LA',
    'ps': 'ps-AF',
    'sd': 'sd-IN',
    'kk': 'kk-KZ',
    'uz': 'uz-UZ',
    'az': 'az-AZ',
    'ku': 'ckb-IQ',
    'mk': 'mk-MK',
    'be': 'be-BY',
    'mt': 'mt-MT',
    'gd': 'gd-GB',
    'cy': 'cy-GB',
    'hy': 'hy-AM',
    'ka': 'ka-GE',
    'eu': 'eu-ES',
    'tg': 'tg-TJ',
    'ky': 'ky-KG',
    'tk': 'tk-TM',
    'bo': 'bo-CN',
    'mi': 'mi-NZ',
}

TTS_VOICE_BY_LANGUAGE: dict[str, str] = {
    'en': 'en-US-Neural2-D',
    'us': 'en-US-Neural2-D',
    'fr': 'fr-FR-Neural2-D',
    'es': 'es-ES-Neural2-D',
    'xl': 'es-US-Neural2-B',
    'de': 'de-DE-Neural2-D',
    'it': 'it-IT-Neural2-F',
    'pt': 'pt-PT-Neural2-A',
    'br': 'pt-BR-Wavenet-A',
    'jv': 'jv-ID-Standard-A',
    'mn': 'mn-MN-Standard-A',
    'sr': 'sr-RS-Standard-A',
    'bs': 'bs-BA-Standard-A',
    'ga': 'ga-IE-Standard-A',
    'ar': 'ar-XA-Wavenet-A',
    'eg': 'ar-XA-Wavenet-A',
    'pd': 'ar-XA-Wavenet-A',
    'sh': 'ar-XA-Wavenet-A',
    'ma': 'ar-XA-Wavenet-A',
    'ae': 'ar-XA-Wavenet-A',
    'ja': 'ja-JP-Standard-A',
    'jp': 'ja-JP-Standard-A',
    'zh': 'cmn-CN-Standard-A',
    'ko': 'ko-KR-Neural2-D',
    'ru': 'ru-RU-Neural2-D',
    'nl': 'nl-BE-Standard-D',
    'nd': 'nl-NL-Standard-F',
    'pl': 'pl-PL-Standard-F',
    'tr': 'tr-TR-Standard-A',
    'sv': 'sv-SE-Standard-C',
    'da': 'da-DK-Standard-F',
    'no': 'nb-NO-Standard-F',
    'fi': 'fi-FI-Standard-B',
    'cs': 'cs-CZ-Neural2-D',
    'hu': 'hu-HU-Neural2-D',
    'ro': 'ro-RO-Standard-B',
    'el': 'el-GR-Standard-B',
    'he': 'he-IL-Neural2-D',
    'hi': 'hi-IN-Standard-D',
    'is': 'is-IS-Standard-B',
    'th': 'th-TH-Standard-A',
    'uk': 'uk-UA-Standard-B',
    'vi': 'vi-VN-Neural2-D',
    'lt': 'lt-LT-Standard-B',
    'lv': 'lv-LV-Standard-B',
    'ee': 'et-EE-Standard-A',
    'id': 'id-ID-Wavenet-D',
    'bn': 'bn-IN-Standard-A',
    'ur': 'ur-PK-Standard-A',
    'fa': 'fa-IR-Standard-A',
    'sw': 'sw-KE-Standard-A',
    'te': 'te-IN-Standard-A',
    'mr': 'mr-IN-Standard-A',
    'ta': 'ta-IN-Standard-A',
    'tl': 'fil-PH-Standard-A',
    'ms': 'ms-MY-Standard-A',
    'gu': 'gu-IN-Standard-A',
    'ca': 'ca-ES-Standard-A',
    'hk': 'yue-HK-Standard-A',
    'pa': 'pa-IN-Standard-A',
    'my': 'my-MM-Standard-A',
    'km': 'km-KH-Standard-A',
    'ne': 'ne-NP-Standard-A',
    'af': 'af-ZA-Standard-A',
    'si': 'si-LK-Standard-A',
    'hr': 'hr-HR-Standard-A',
    'bg': 'bg-BG-Standard-A',
    'sk': 'sk-SK-Standard-A',
    'sl': 'sl-SI-Standard-A',
    'sq': 'sq-AL-Standard-A',
    'am': 'am-ET-Standard-A',
    'ha': 'ha-NG-Standard-A',
    'yo': 'yo-NG-Standard-A',
    'ig': 'ig-NG-Standard-A',
    'om': 'om-ET-Standard-A',
    'so': 'so-SO-Standard-A',
    'mg': 'mg-MG-Standard-A',
    'zu': 'zu-ZA-Standard-A',
    'xh': 'xh-ZA-Standard-A',
    'ti': 'ti-ET-Standard-A',
    'kn': 'kn-IN-Standard-A',
    'ml': 'ml-IN-Standard-A',
    'or': 'or-IN-Standard-A',
    'lo': 'lo-LA-Standard-A',
    'ps': 'ps-AF-Standard-A',
    'sd': 'sd-IN-Standard-A',
    'kk': 'kk-KZ-Standard-A',
    'uz': 'uz-UZ-Standard-A',
    'az': 'az-AZ-Standard-A',
    'ku': 'ckb-IQ-Standard-A',
    'mk': 'mk-MK-Standard-A',
    'be': 'be-BY-Standard-A',
    'mt': 'mt-MT-Standard-A',
    'gd': 'gd-GB-Standard-A',
    'cy': 'cy-GB-Standard-A',
    'hy': 'hy-AM-Standard-A',
    'ka': 'ka-GE-Standard-A',
    'eu': 'eu-ES-Standard-A',
    'tg': 'tg-TJ-Standard-A',
    'ky': 'ky-KG-Standard-A',
    'tk': 'tk-TM-Standard-A',
    'bo': 'bo-CN-Standard-A',
    'mi': 'mi-NZ-Standard-A',
}


def language_has_tts_support(language_code: str) -> bool:
    """True when Google Cloud TTS locale and voice are configured for this DB language code."""
    key = (language_code or "").strip().lower()
    return key in TTS_LOCALE_BY_LANGUAGE and key in TTS_VOICE_BY_LANGUAGE


def get_language_code_for_tts(language_code: str) -> str:
    """
    Map language codes to Google Cloud TTS language codes.

    Raises:
        ValidationError: When TTS is not configured for the language.
    """
    key = (language_code or "").strip().lower()
    locale = TTS_LOCALE_BY_LANGUAGE.get(key)
    if locale is None:
        raise ValidationError(f"TTS is not supported for language: {language_code}")
    return locale


def get_voice_name_for_language(language_code: str) -> str:
    """
    Get a suitable voice name for the given language.

    Raises:
        ValidationError: When TTS is not configured for the language.
    """
    key = (language_code or "").strip().lower()
    voice = TTS_VOICE_BY_LANGUAGE.get(key)
    if voice is None:
        raise ValidationError(f"TTS is not supported for language: {language_code}")
    return voice


def _get_tts_client():
    """
    Get a Google Cloud TTS client with proper credentials.
    
    Returns:
        TextToSpeechClient instance
        
    Raises:
        InfrastructureError: If client initialization fails
    """
    try:
        from google.cloud import texttospeech
    except ImportError:
        raise InfrastructureError(
            "Google Cloud Text-to-Speech library not installed. Please install it with: pip install google-cloud-texttospeech"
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

    # Fallback: use Firebase service account JSON (same project can have TTS enabled)
    if not credentials:
        firebase_json = os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
        if firebase_json:
            try:
                credentials_dict = json.loads(firebase_json)
                credentials = service_account.Credentials.from_service_account_info(credentials_dict)
                logger.info("Loaded TTS credentials from FIREBASE_SERVICE_ACCOUNT_JSON")
            except (json.JSONDecodeError, Exception) as e:
                logger.warning("FIREBASE_SERVICE_ACCOUNT_JSON invalid for TTS: %s", e)

    if not credentials and not creds_path and not os.getenv("GOOGLE_APPLICATION_CREDENTIALS_JSON"):
        logger.warning("No TTS credentials; attempting Application Default Credentials.")

    try:
        if credentials:
            return texttospeech.TextToSpeechClient(credentials=credentials)
        return texttospeech.TextToSpeechClient()
    except Exception as e:
        error_detail = str(e)
        logger.error(f"Failed to initialize TTS client: {error_detail}")
        if "credentials" in error_detail.lower() or "authentication" in error_detail.lower():
            raise InfrastructureError(
                "TTS needs Google credentials. If you use Firebase, enable Text-to-Speech once: "
                "https://console.cloud.google.com/apis/library/texttospeech.googleapis.com"
            )
        raise InfrastructureError(f"Failed to initialize TTS client: {error_detail}")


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
        InfrastructureError: If audio generation fails
    """
    try:
        from google.cloud import texttospeech
    except ImportError:
        raise InfrastructureError(
            "Google Cloud Text-to-Speech library not installed. Please install it with: pip install google-cloud-texttospeech"
        )
    
    try:
        client = _get_tts_client()
        
        # Get language and voice settings
        tts_language_code = get_language_code_for_tts(language_code)
        voice_name = get_voice_name_for_language(language_code)
        
        # Configure the synthesis input
        synthesis_input = texttospeech.SynthesisInput(text=text)
        
        # Configure the voice - omit ssml_gender to allow any gender (avoids 400 when voice gender doesn't match)
        voice = texttospeech.VoiceSelectionParams(
            language_code=tts_language_code,
            name=voice_name,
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
        
    except InfrastructureError:
        raise
    except Exception as e:
        error_detail = str(e)
        logger.error(f"Failed to generate audio with Google Cloud TTS: {error_detail}")
        err_lower = error_detail.lower()
        # API not enabled (one-time fix): direct link to enable
        if "403" in error_detail or "disabled" in err_lower or "has not been used" in err_lower:
            raise InfrastructureError(
                "Text-to-Speech API is not enabled for this project. "
                "Enable it once (free tier available): "
                "https://console.cloud.google.com/apis/library/texttospeech.googleapis.com"
            )
        if "credentials" in err_lower or "authentication" in err_lower:
            raise InfrastructureError(
                "TTS needs Google credentials. If you use Firebase, enable Text-to-Speech once: "
                "https://console.cloud.google.com/apis/library/texttospeech.googleapis.com"
            )
        raise InfrastructureError(f"Failed to generate audio: {error_detail}")


def get_audio_file_path(lemma_id: int) -> Path:
    """
    Get the file path for a lemma's audio file.
    
    Args:
        lemma_id: The lemma ID
        
    Returns:
        Path to the audio file
    """
    assets_dir = ensure_assets_directory(
        subdirectories=["audio"],
        allow_local_fallback=False,
    )
    audio_dir = assets_dir / "audio"
    return audio_dir / f"{lemma_id}.mp3"


def get_lemma_audio_url(lemma_id: int, *, version: Optional[int] = None) -> Optional[str]:
    """Public audio URL, or None if there is no file."""
    if object_storage_enabled():
        mtime = version if version is not None else _read_lemma_audio_mtime(lemma_id)
        if not mtime:
            return None
        return public_asset_url(f"/assets/audio/{lemma_id}.mp3", version=mtime)
    path = get_audio_file_path(lemma_id)
    if not path.exists():
        return None
    return public_asset_url(f"/assets/audio/{lemma_id}.mp3", version=int(path.stat().st_mtime))


def _read_lemma_audio_mtime(lemma_id: int) -> Optional[int]:
    with Session(engine) as session:
        lemma = session.get(Lemma, lemma_id)
        return None if lemma is None else lemma.audio_mtime


def _stamp_lemma_audio_mtime(
    lemma_id: int, mtime: int, session: Optional[Session] = None
) -> None:
    owns = session is None
    sess = Session(engine) if owns else session
    try:
        lemma = sess.get(Lemma, lemma_id)
        if lemma is None:
            return
        lemma.audio_mtime = mtime
        sess.add(lemma)
        if owns:
            sess.commit()
        else:
            sess.flush()
    finally:
        if owns:
            sess.close()


def lemma_audio_bytes(lemma_id: int) -> Optional[bytes]:
    """Existing audio bytes from R2 or disk, or None."""
    if object_storage_enabled():
        return get_object_bytes(f"/assets/audio/{lemma_id}.mp3")
    path = get_audio_file_path(lemma_id)
    if path.exists():
        return path.read_bytes()
    return None


def lemma_has_audio(lemma_id: int, lemma: Optional[Lemma] = None) -> bool:
    if object_storage_enabled():
        mtime = lemma.audio_mtime if lemma is not None else _read_lemma_audio_mtime(lemma_id)
        if mtime:
            return True
        return object_exists(f"/assets/audio/{lemma_id}.mp3")
    return get_audio_file_path(lemma_id).exists()


def get_lemma_ids_with_audio() -> Set[int]:
    if object_storage_enabled():
        with Session(engine) as session:
            rows = session.exec(select(Lemma.id).where(Lemma.audio_mtime.isnot(None))).all()
            return {int(row) for row in rows if row is not None}
    assets_dir = ensure_assets_directory(
        subdirectories=["audio"],
        allow_local_fallback=False,
    )
    audio_dir = assets_dir / "audio"
    result: Set[int] = set()
    for p in audio_dir.glob("*.mp3"):
        try:
            result.add(int(p.stem))
        except ValueError:
            continue
    return result


def get_audio_file_path_from_url(audio_url: str) -> Optional[Path]:
    """
    Get the file path from an audio URL.
    
    Args:
        audio_url: The audio URL (e.g., "/assets/audio/123.mp3")
        
    Returns:
        Path to the audio file, or None if URL format is not supported
    """
    path_part = asset_path_from_url(audio_url)
    if not path_part or not path_part.startswith("/assets/audio/"):
        return None

    audio_filename = path_part.replace("/assets/audio/", "")
    assets_dir = ensure_assets_directory(
        subdirectories=["audio"],
        allow_local_fallback=False,
    )
    audio_dir = assets_dir / "audio"
    return audio_dir / audio_filename


def spoken_term_override_for_generation(
    session: Session,
    *,
    user_id: int,
    lemma: Lemma,
    force: bool,
    term: Optional[str],
) -> Optional[str]:
    """Authorize a TTS write and return an editor-only spoken-text override.

    Call only when audio is missing or ``force`` is set. A dictionary-visible
    learner may fill missing audio, but the spoken text always comes from the
    lemma. Replacing an existing file, or speaking client-supplied text,
    requires edit access on the concept.
    """
    from app.services.concept_service.acl import (
        user_can_edit_concept,
        user_can_generate_lemma_for_concept,
    )

    concept_id = int(lemma.concept_id)
    can_edit = user_can_edit_concept(session, concept_id, user_id)
    if force and not can_edit:
        raise AuthorizationError("Cannot replace audio for this card")
    if not can_edit and not user_can_generate_lemma_for_concept(
        session, concept_id, user_id
    ):
        raise AuthorizationError("Cannot generate audio for this card")
    requested = (term or "").strip()
    if can_edit and requested:
        return requested
    return None


def generate_and_store_lemma_audio(
    session: Session,
    lemma: Lemma,
    term_override: Optional[str] = None,
) -> str:
    """
    Generate TTS audio for a lemma and store it, updating the lemma's audio_url.
    Uses pronunciation-script lemma text when available, with fallback to default
    script text (or term_override for explicit TTS text when provided).
    Safe to call after lemma is committed.
    """
    pronunciation_term = (
        get_pronunciation_script_text_for_lemma(session, lemma.id)
        if lemma.id is not None
        else None
    )
    default_term = (
        get_default_script_text_for_lemma(session, lemma.id)
        if lemma.id is not None
        else None
    )
    # Explicit override remains highest priority for forced refresh/admin flows.
    source_term = (
        term_override
        if term_override is not None
        else (pronunciation_term or default_term or "")
    )
    term = source_term.strip()
    if not term:
        logger.warning("Skipping audio for lemma %s: no term", lemma.id)
        raise ValidationError("Lemma has no term to speak")
    text_to_speak = strip_emojis(term)
    if not text_to_speak:
        logger.warning("Skipping audio for lemma %s: no speakable text after stripping emojis", lemma.id)
        raise ValidationError(
            "No speakable text after removing emojis. Check that the term contains valid characters for the language."
        )
    language_code = lemma.language_code or ""
    if not language_code:
        logger.warning("Skipping audio for lemma %s: no language_code", lemma.id)
        raise ValidationError("Lemma has no language code")
    if not language_has_tts_support(language_code):
        logger.info(
            "Skipping audio for lemma %s: TTS not supported for language %s",
            lemma.id,
            language_code,
        )
        raise ValidationError(f"TTS is not supported for language: {language_code}")
    try:
        audio_bytes = generate_audio_with_google_tts(text_to_speak, language_code)
    except (InfrastructureError, ValidationError):
        raise
    except Exception as e:
        logger.error("Failed to generate audio for lemma %s: %s", lemma.id, e)
        raise
    mtime = int(time.time())
    if object_storage_enabled():
        put_public_bytes(f"/assets/audio/{lemma.id}.mp3", audio_bytes, "audio/mpeg")
        _stamp_lemma_audio_mtime(lemma.id, mtime, session)
        lemma.audio_mtime = mtime
        return text_to_speak

    audio_path = get_audio_file_path(lemma.id)
    try:
        with open(audio_path, "wb") as f:
            f.write(audio_bytes)
        logger.info("Saved audio file to: %s", audio_path)
    except Exception as e:
        logger.error("Failed to save audio file for lemma %s: %s", lemma.id, e)
        raise InfrastructureError(f"Failed to save audio file: {str(e)}")
    _stamp_lemma_audio_mtime(lemma.id, mtime, session)
    lemma.audio_mtime = mtime
    return text_to_speak


def generate_and_store_lemma_audio_by_id(
    lemma_id: int, term_override: Optional[str] = None
) -> Optional[str]:
    """
    Load lemma by id, then generate and store TTS audio. Used from background jobs
    where no session is available. Returns the spoken text, or None if skipped.
    """
    with Session(engine) as session:
        lemma = session.get(Lemma, lemma_id)
        if not lemma:
            logger.warning("Lemma %s not found, skipping audio generation", lemma_id)
            return None
        if not language_has_tts_support(lemma.language_code or ""):
            logger.info(
                "Skipping audio for lemma %s: TTS not supported for language %s",
                lemma_id,
                lemma.language_code,
            )
            return None
        spoken = generate_and_store_lemma_audio(
            session, lemma, term_override=term_override
        )
        session.commit()
        return spoken

