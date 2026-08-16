"""
Populate language_script rows from languages and script tables.

Usage:
    cd api && python scripts/populate_language_scripts.py

Note: script.show_in_app is managed by Alembic migrations (e.g. hiragana is hidden).
This script only upserts the language_script rows listed below; it does not delete
extra links or modify show_in_app.
"""
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Language, LanguageScript, Script


LANGUAGE_SCRIPT_CODES = {
    "en": ["latin"],
    "es": ["latin"],
    "it": ["latin"],
    "fr": ["latin"],
    "de": ["latin"],
    "nl": ["latin"],
    "lt": ["latin"],
    "lv": ["latin"],
    "pt": ["latin"],
    "br": ["latin"],
    "is": ["latin"],
    "da": ["latin"],
    "fi": ["latin"],
    "no": ["latin"],
    "sv": ["latin"],
    "ro": ["latin"],
    "pl": ["latin"],
    "tr": ["latin"],
    "ev": ["latin"],
    "eo": ["latin"],
    "ee": ["latin"],
    "jp": ["latin_translit", "kanji", "hiragana"],
    "zh": ["latin_translit", "han_simplified", "han_traditional"],
    "ar": ["latin_translit", "arabic"],
    "eg": ["latin_translit", "arabic"],
    "pd": ["latin_translit", "arabic"],
    "sh": ["latin_translit", "arabic"],
    "ma": ["latin_translit", "arabic"],
    "ae": ["latin_translit", "arabic"],
    "el": ["latin_translit", "greek"],
    "uk": ["latin_translit", "cyrillic"],
    "ru": ["latin_translit", "cyrillic"],
    "he": ["latin_translit", "hebrew"],
    "hi": ["latin_translit", "devanagari"],
    "th": ["latin_translit", "thai"],
    "ko": ["latin_translit", "hangul"],
    "id": ["latin"],
    "vi": ["latin"],
    "bn": ["latin_translit", "bengali"],
    "ur": ["latin_translit", "arabic"],
    "fa": ["latin_translit", "arabic"],
    "sw": ["latin"],
    "te": ["latin_translit", "telugu"],
    "mr": ["latin_translit", "devanagari"],
    "ta": ["latin_translit", "tamil"],
    "tl": ["latin"],
    "ms": ["latin"],
    "gu": ["latin_translit", "gujarati"],
    "ca": ["latin"],
    "cs": ["latin"],
    "hu": ["latin"],
    "hk": ["latin_translit", "han_traditional"],
    "wu": ["latin_translit", "han_simplified"],
    "pa": ["latin_translit", "gurmukhi", "arabic"],
    "my": ["latin_translit", "myanmar"],
    "km": ["latin_translit", "khmer"],
    "ne": ["latin_translit", "devanagari"],
    "af": ["latin"],
    "si": ["latin_translit", "sinhala"],
    "hr": ["latin"],
    "bg": ["latin_translit", "cyrillic"],
    "sk": ["latin"],
    "sl": ["latin"],
    "sq": ["latin"],
    "am": ["latin_translit", "geez"],
    "ha": ["latin"],
    "yo": ["latin"],
    "ig": ["latin"],
    "om": ["latin"],
    "so": ["latin"],
    "mg": ["latin"],
    "zu": ["latin"],
    "xh": ["latin"],
    "ti": ["latin_translit", "geez"],
    "us": ["latin"],
    "nd": ["latin"],
    "xl": ["latin"],
    "jv": ["latin"],
    "mn": ["latin_translit", "cyrillic", "mongolian_traditional"],
    "sr": ["latin", "cyrillic"],
    "bs": ["latin"],
    "ga": ["latin"],
    "kn": ["latin_translit", "kannada"],
    "ml": ["latin_translit", "malayalam"],
    "or": ["latin_translit", "oriya"],
    "lo": ["latin_translit", "lao"],
    "ps": ["latin_translit", "arabic"],
    "sd": ["latin_translit", "arabic"],
    "kk": ["latin_translit", "cyrillic"],
    "uz": ["latin"],
    "az": ["latin"],
    "ku": ["latin_translit", "latin", "arabic"],
    "mk": ["latin_translit", "cyrillic"],
    "be": ["latin_translit", "cyrillic"],
    "mt": ["latin"],
    "gd": ["latin"],
    "cy": ["latin"],
    "hy": ["latin_translit", "armenian"],
    "ka": ["latin_translit", "georgian"],
    "eu": ["latin"],
    "tg": ["latin_translit", "cyrillic"],
    "ky": ["latin_translit", "cyrillic"],
    "tk": ["latin"],
    "bo": ["latin_translit", "tibetan"],
    "ia": ["latin"],
    "la": ["latin"],
    "sa": ["latin_translit", "devanagari"],
    "ag": ["latin_translit", "greek"],
    "on": ["latin"],
    "mi": ["latin"],
    "dt": ["latin"],
    "hv": ["latin"],
    "pi": ["latin_translit", "devanagari"],
    "oe": ["latin"],
    "wy": ["latin_translit", "han_traditional"],
    "bh": ["latin_translit", "hebrew"],
    "cu": ["latin_translit", "cyrillic"],
}

DEFAULT_SCRIPT_CODE_BY_LANGUAGE = {
    # Multi-script languages: default to the script typically used for native reading.
    "jp": "kanji",
    "zh": "han_simplified",
    "ar": "arabic",
    "eg": "arabic",
    "pd": "arabic",
    "sh": "arabic",
    "ma": "arabic",
    "ae": "arabic",
    "el": "greek",
    "uk": "cyrillic",
    "ru": "cyrillic",
    "he": "hebrew",
    "hi": "devanagari",
    "th": "thai",
    "ko": "hangul",
    "bn": "bengali",
    "ur": "arabic",
    "fa": "arabic",
    "te": "telugu",
    "mr": "devanagari",
    "ta": "tamil",
    "gu": "gujarati",
    "hk": "han_traditional",
    "wu": "han_simplified",
    "pa": "gurmukhi",
    "my": "myanmar",
    "km": "khmer",
    "ne": "devanagari",
    "si": "sinhala",
    "bg": "cyrillic",
    "am": "geez",
    "ti": "geez",
    "mn": "cyrillic",
    "sr": "cyrillic",
    "kn": "kannada",
    "ml": "malayalam",
    "or": "oriya",
    "lo": "lao",
    "ps": "arabic",
    "sd": "arabic",
    "kk": "cyrillic",
    "ku": "latin",
    "mk": "cyrillic",
    "be": "cyrillic",
    "hy": "armenian",
    "ka": "georgian",
    "tg": "cyrillic",
    "ky": "cyrillic",
    "bo": "tibetan",
    "sa": "devanagari",
    "ag": "greek",
    "pi": "devanagari",
    "wy": "han_traditional",
    "bh": "hebrew",
    "cu": "cyrillic",
}

PRONUNCIATION_SCRIPT_CODE_BY_LANGUAGE = {
    # Japanese TTS uses hiragana (hidden auxiliary script).
    "jp": "hiragana",
    "zh": "han_simplified",
    "ar": "arabic",
    "eg": "arabic",
    "pd": "arabic",
    "sh": "arabic",
    "ma": "arabic",
    "ae": "arabic",
    "el": "greek",
    "uk": "cyrillic",
    "ru": "cyrillic",
    "he": "hebrew",
    "hi": "devanagari",
    "th": "thai",
    "ko": "hangul",
    "bn": "bengali",
    "ur": "arabic",
    "fa": "arabic",
    "te": "telugu",
    "mr": "devanagari",
    "ta": "tamil",
    "gu": "gujarati",
    "hk": "han_traditional",
    "wu": "han_simplified",
    "pa": "gurmukhi",
    "my": "myanmar",
    "km": "khmer",
    "ne": "devanagari",
    "si": "sinhala",
    "bg": "cyrillic",
    "am": "geez",
    "ti": "geez",
    "mn": "cyrillic",
    "sr": "cyrillic",
    "kn": "kannada",
    "ml": "malayalam",
    "or": "oriya",
    "lo": "lao",
    "ps": "arabic",
    "sd": "arabic",
    "kk": "cyrillic",
    "ku": "latin",
    "mk": "cyrillic",
    "be": "cyrillic",
    "hy": "armenian",
    "ka": "georgian",
    "tg": "cyrillic",
    "ky": "cyrillic",
    "bo": "tibetan",
    "sa": "devanagari",
    "ag": "greek",
    "pi": "devanagari",
    "wy": "han_traditional",
    "bh": "hebrew",
    "cu": "cyrillic",
}


def main() -> None:
    with Session(engine) as session:
        available_languages = {
            code for code in session.exec(select(Language.code)).all()
        }
        available_scripts = {
            code: script_id
            for code, script_id in session.exec(select(Script.code, Script.id)).all()
        }

        missing_languages = sorted(set(LANGUAGE_SCRIPT_CODES.keys()) - available_languages)
        if missing_languages:
            raise RuntimeError(f"Missing languages: {missing_languages}")

        requested_scripts = {code for values in LANGUAGE_SCRIPT_CODES.values() for code in values}
        missing_scripts = sorted(requested_scripts - set(available_scripts.keys()))
        if missing_scripts:
            raise RuntimeError(f"Missing scripts: {missing_scripts}")

        inserted = 0
        updated = 0
        for language_code, script_codes in LANGUAGE_SCRIPT_CODES.items():
            default_script_code = DEFAULT_SCRIPT_CODE_BY_LANGUAGE.get(
                language_code, script_codes[0]
            )
            pronunciation_script_code = PRONUNCIATION_SCRIPT_CODE_BY_LANGUAGE.get(
                language_code, default_script_code
            )
            for idx, script_code in enumerate(script_codes, start=1):
                script_id = available_scripts[script_code]
                existing = session.get(LanguageScript, (language_code, script_id))
                is_default = script_code == default_script_code
                is_pronunciation = script_code == pronunciation_script_code
                if existing is None:
                    session.add(
                        LanguageScript(
                            language_code=language_code,
                            script_id=script_id,
                            is_default=is_default,
                            is_pronunciation=is_pronunciation,
                            learning_order=idx,
                        )
                    )
                    inserted += 1
                else:
                    if (
                        existing.is_default != is_default
                        or existing.is_pronunciation != is_pronunciation
                        or existing.learning_order != idx
                    ):
                        existing.is_default = is_default
                        existing.is_pronunciation = is_pronunciation
                        existing.learning_order = idx
                        session.add(existing)
                        updated += 1

        session.commit()
        print(f"language_script upsert complete: inserted={inserted}, updated={updated}")


if __name__ == "__main__":
    main()
