"""
Audio service for text-to-speech generation using Google Cloud TTS.
"""
import base64
import json
import logging
import os
from typing import Optional

from google.oauth2 import service_account
from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import InfrastructureError, ValidationError
from app.models.models import Lemma
from app.services.lemma_service.script import (
    get_default_script_text_for_lemma,
    get_pronunciation_script_text_for_lemma,
)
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
    'ur': 'ur-IN',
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

# Voices checked against Google's list (client.list_voices(), 2026-12-12). Languages Google has
# no voice for are left out, so they have no audio (has_tts false): Javanese, Mongolian,
# Bosnian, Irish, Persian, Burmese, Khmer, Nepali, Sinhala, Albanian, Hausa, Yoruba,
# Igbo, Oromo, Somali, Malagasy, Zulu, Xhosa, Tigrinya, Odia, Lao, Pashto, Sindhi, Kazakh,
# Uzbek, Azerbaijani, Kurdish, Macedonian, Belarusian, Maltese, Scottish Gaelic, Welsh,
# Armenian, Georgian, Tajik, Kyrgyz, Turkmen, Tibetan, Maori.
TTS_VOICE_BY_LANGUAGE: dict[str, str] = {
    'en': 'en-US-Neural2-D',
    'us': 'en-US-Neural2-D',
    'fr': 'fr-FR-Neural2-F',
    'es': 'es-ES-Neural2-A',
    'xl': 'es-US-Neural2-B',
    'de': 'de-DE-Neural2-G',
    'it': 'it-IT-Neural2-F',
    'pt': 'pt-PT-Wavenet-E',
    'br': 'pt-BR-Wavenet-A',
    'sr': 'sr-RS-Standard-B',
    'ar': 'ar-XA-Wavenet-A',
    'eg': 'ar-XA-Wavenet-A',
    'pd': 'ar-XA-Wavenet-A',
    'sh': 'ar-XA-Wavenet-A',
    'ma': 'ar-XA-Wavenet-A',
    'ae': 'ar-XA-Wavenet-A',
    'ja': 'ja-JP-Standard-A',
    'jp': 'ja-JP-Standard-A',
    'zh': 'cmn-CN-Standard-A',
    'ko': 'ko-KR-Neural2-A',
    'ru': 'ru-RU-Wavenet-A',
    'nl': 'nl-BE-Standard-D',
    'nd': 'nl-NL-Standard-F',
    'pl': 'pl-PL-Standard-F',
    'tr': 'tr-TR-Standard-A',
    'sv': 'sv-SE-Standard-C',
    'da': 'da-DK-Standard-F',
    'no': 'nb-NO-Standard-F',
    'fi': 'fi-FI-Standard-B',
    'cs': 'cs-CZ-Wavenet-B',
    'hu': 'hu-HU-Wavenet-B',
    'ro': 'ro-RO-Standard-B',
    'el': 'el-GR-Standard-B',
    'he': 'he-IL-Wavenet-A',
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
    'ur': 'ur-IN-Wavenet-A',  # Google has Urdu (India) only
    'sw': 'sw-KE-Chirp3-HD-Achernar',
    'te': 'te-IN-Standard-A',
    'mr': 'mr-IN-Standard-A',
    'ta': 'ta-IN-Standard-A',
    'tl': 'fil-PH-Standard-A',
    'ms': 'ms-MY-Standard-A',
    'gu': 'gu-IN-Standard-A',
    'ca': 'ca-ES-Standard-B',
    'hk': 'yue-HK-Standard-A',
    'pa': 'pa-IN-Standard-A',
    'af': 'af-ZA-Standard-A',
    'hr': 'hr-HR-Chirp3-HD-Achernar',
    'bg': 'bg-BG-Standard-B',
    'sk': 'sk-SK-Wavenet-B',
    'sl': 'sl-SI-Chirp3-HD-Achernar',
    'am': 'am-ET-Standard-A',
    'kn': 'kn-IN-Standard-A',
    'ml': 'ml-IN-Standard-A',
    'eu': 'eu-ES-Standard-B',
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
        try:
            response = client.synthesize_speech(
                input=synthesis_input,
                voice=voice,
                audio_config=audio_config
            )
        except Exception as e:
            if "does not exist" not in str(e).lower():
                raise
            # A voice name of ours Google does not have: let it pick one for the language.
            logger.warning("TTS voice %s does not exist; using the language's default voice", voice_name)
            response = client.synthesize_speech(
                input=synthesis_input,
                voice=texttospeech.VoiceSelectionParams(language_code=tts_language_code),
                audio_config=audio_config,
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


def generate_and_store_lemma_audio(
    session: Session,
    lemma: Lemma,
    term_override: Optional[str] = None,
    text: Optional[str] = None,
) -> str:
    """
    Generate TTS audio for a lemma and store it as the clip of ``text``: the text the
    learner is shown (default: the lemma's canonical spoken text, i.e. its pronunciation
    script text, else its default script text). ``term_override`` is spoken instead of the
    text (an editor's fix of the pronunciation); the clip still belongs to ``text``.
    Returns the spoken text. Caller commits.
    """
    from app.services.lemma_service.audio_clips import store_clip

    shown = (text or "").strip()
    if not shown and lemma.id is not None:
        shown = (
            get_pronunciation_script_text_for_lemma(session, lemma.id)
            or get_default_script_text_for_lemma(session, lemma.id)
            or ""
        ).strip()
    term = (term_override if term_override is not None else shown).strip()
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
    store_clip(session, lemma.id, shown or term, audio_bytes)
    return text_to_speak


def generate_and_store_lemma_audio_by_id(
    lemma_id: int, term_override: Optional[str] = None, text: Optional[str] = None
) -> Optional[str]:
    """
    Load lemma by id, then generate and store the clip of ``text`` (see
    generate_and_store_lemma_audio). Used from background jobs where no session is
    available. Returns the spoken text, or None if skipped.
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
            session, lemma, term_override=term_override, text=text
        )
        session.commit()
        return spoken
