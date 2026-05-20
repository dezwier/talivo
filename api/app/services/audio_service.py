"""
Audio service for text-to-speech generation using Google Cloud TTS.
"""
import logging
import os
import base64
import json
from pathlib import Path
from typing import Optional, Set

from google.oauth2 import service_account
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Lemma
from app.services.lemma_script_service import (
    get_default_script_text_for_lemma,
    get_pronunciation_script_text_for_lemma,
)
from app.core.exceptions import InfrastructureError, ValidationError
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
        'us': 'en-US',
        'fr': 'fr-FR',
        'es': 'es-ES',
        'xl': 'es-US',  # Latin American Spanish (DB code xl)
        'de': 'de-DE',
        'it': 'it-IT',
        'pt': 'pt-PT',
        'br': 'pt-BR',
        'ar': 'ar-XA',  # Arabic
        'ja': 'ja-JP',  # Japanese (ISO 639-1)
        'jp': 'ja-JP',  # Japanese (DB uses 'jp' - 004_insert_languages)
        'zh': 'zh-CN',  # Chinese
        'ko': 'ko-KR',  # Korean
        'ru': 'ru-RU',  # Russian
        'nl': 'nl-NL',  # Dutch (Flemish)
        'nd': 'nl-NL',  # Dutch (Netherlands)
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
        'is': 'is-IS',  # Icelandic
        'th': 'th-TH',  # Thai
        'uk': 'uk-UA',  # Ukrainian
        'vi': 'vi-VN',  # Vietnamese
        'lt': 'lt-LT',  # Lithuanian
        'lv': 'lv-LV',  # Latvian
        'ee': 'et-EE',  # Estonian (DB uses 'ee'; ISO 639-1 / Google TTS use 'et')
        'id': 'id-ID',
        'bn': 'bn-IN',
        'ur': 'ur-PK',
        'fa': 'fa-IR',
        'sw': 'sw-KE',
        'te': 'te-IN',
        'mr': 'mr-IN',
        'ta': 'ta-IN',
        'tl': 'fil-PH',  # Filipino (Google TTS uses fil)
        'ms': 'ms-MY',
        'gu': 'gu-IN',
        'ca': 'ca-ES',
        'hk': 'yue-HK',  # Cantonese (DB code hk; ISO yue)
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
        'ku': 'ckb-IQ',  # Central Kurdish (Sorani); Kurmanji TTS not in Google Cloud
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
        'us': 'en-US-Neural2-D',
        'fr': 'fr-FR-Neural2-D',
        'es': 'es-ES-Neural2-D',
        'xl': 'es-US-Neural2-B',
        'de': 'de-DE-Neural2-D',
        'it': 'it-IT-Neural2-F',  # Male voice (Neural2-D doesn't exist for Italian)
        'pt': 'pt-PT-Neural2-A',
        'br': 'pt-BR-Wavenet-A',
        'jv': 'jv-ID-Standard-A',
        'mn': 'mn-MN-Standard-A',
        'sr': 'sr-RS-Standard-A',
        'bs': 'bs-BA-Standard-A',
        'ga': 'ga-IE-Standard-A',
        'ar': 'ar-XA-Wavenet-A',
        'ja': 'ja-JP-Standard-A',  # Neural2-D does not exist for Japanese
        'jp': 'ja-JP-Standard-A',  # Japanese (DB uses 'jp')
        'zh': 'cmn-CN-Standard-A',  # Mandarin Chinese
        'ko': 'ko-KR-Neural2-D',
        'ru': 'ru-RU-Neural2-D',
        'nl': 'nl-BE-Standard-D',  # Neural2 voices don't exist for nl-NL
        'nd': 'nl-NL-Standard-F',  # Netherlands Dutch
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
        'lt': 'lt-LT-Standard-B',  # Native Lithuanian (Neural2 may not exist)
        'lv': 'lv-LV-Standard-B',  # Latvian
        'ee': 'et-EE-Standard-A',  # Estonian (DB uses 'ee'; Google TTS uses 'et')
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
    }
    
    # Return mapped voice or default to en-US
    return voice_map.get(language_code.lower(), 'en-US-Neural2-D')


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


def get_lemma_audio_url(lemma_id: int) -> Optional[str]:
    """
    Get the audio URL for a lemma if the file exists (generated on the fly from id + extension).
    
    Args:
        lemma_id: The lemma ID
        
    Returns:
        URL like "/assets/audio/{lemma_id}.mp3" if file exists, else None
    """
    path = get_audio_file_path(lemma_id)
    return f"/assets/audio/{lemma_id}.mp3" if path.exists() else None


def get_lemma_ids_with_audio() -> Set[int]:
    """
    Return set of lemma IDs that have an audio file on disk (for has_audio filter).
    """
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
    if not audio_url or not audio_url.startswith("/assets/audio/"):
        return None
    
    audio_filename = audio_url.replace("/assets/audio/", "")
    assets_dir = ensure_assets_directory(
        subdirectories=["audio"],
        allow_local_fallback=False,
    )
    audio_dir = assets_dir / "audio"
    return audio_dir / audio_filename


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
    try:
        audio_bytes = generate_audio_with_google_tts(text_to_speak, language_code)
    except (InfrastructureError, ValidationError):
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
        raise InfrastructureError(f"Failed to save audio file: {str(e)}")
    # Path is lemma_id.mp3; no DB URL stored
    return text_to_speak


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

