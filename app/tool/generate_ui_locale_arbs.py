#!/usr/bin/env python3
"""Generate app_de/es/it/pt.arb from app_en.arb with placeholder-safe translation."""

from __future__ import annotations

import json
import re
import sys
import time
from pathlib import Path

from deep_translator import GoogleTranslator

L10N_DIR = Path(__file__).resolve().parent.parent / "lib" / "src" / "l10n"
EN_PATH = L10N_DIR / "app_en.arb"

LOCALES = {
    "de": "de",
    "es": "es",
    "it": "it",
    "pt": "pt",
}

# Curated language display names (exonyms in each UI language).
LANG_NAMES: dict[str, dict[str, str]] = {
    "de": {
        "langAr": "Arabisch (Hocharabisch)",
        "langEg": "Arabisch (Ägyptisch)",
        "langPd": "Arabisch (Palästinensisch)",
        "langSh": "Arabisch (Levantinisch)",
        "langMa": "Arabisch (Maghrebinisch)",
        "langAe": "Arabisch (Golf)",
        "langDe": "Deutsch",
        "langEs": "Spanisch (Spanien)",
        "langXl": "Spanisch (Lateinamerika)",
        "langFr": "Französisch",
        "langIt": "Italienisch",
        "langJa": "Japanisch",
        "langPt": "Portugiesisch (Portugal)",
        "langBr": "Portugiesisch (Brasilien)",
        "langJv": "Javanisch",
        "langMn": "Mongolisch",
        "langSr": "Serbisch",
        "langBs": "Bosnisch",
        "langGa": "Irisch (Gälisch)",
        "langTr": "Türkisch",
        "langHi": "Hindi",
        "langNo": "Norwegisch",
        "langSv": "Schwedisch",
        "langFi": "Finnisch",
        "langIs": "Isländisch",
        "langZh": "Mandarin-Chinesisch",
        "langTh": "Thailändisch",
        "langDa": "Dänisch",
        "langEl": "Griechisch",
        "langPl": "Polnisch",
        "langUk": "Ukrainisch",
        "langRu": "Russisch",
        "langHe": "Hebräisch",
        "langRo": "Rumänisch",
        "langEv": "Elbisch (Sindarin)",
        "langEo": "Esperanto",
        "langEe": "Estnisch",
        "langLv": "Lettisch",
        "langBn": "Bengalisch",
        "langCa": "Katalanisch",
        "langCs": "Tschechisch",
        "langFa": "Persisch",
        "langGu": "Gujarati",
        "langHu": "Ungarisch",
        "langHk": "Kantonesisch",
        "langId": "Indonesisch",
        "langKo": "Koreanisch",
        "langMr": "Marathi",
        "langMs": "Malaiisch",
        "langSw": "Suaheli",
        "langTa": "Tamil",
        "langTe": "Telugu",
        "langTl": "Filipino",
        "langUr": "Urdu",
        "langVi": "Vietnamesisch",
        "langWu": "Wu (Shanghainesisch)",
        "langPa": "Punjabi",
        "langMy": "Birmanisch",
        "langKm": "Khmer",
        "langNe": "Nepalesisch",
        "langAf": "Afrikaans",
        "langSi": "Singhalesisch",
        "langHr": "Kroatisch",
        "langBg": "Bulgarisch",
        "langSk": "Slowakisch",
        "langSl": "Slowenisch",
        "langSq": "Albanisch",
        "langAm": "Amharisch",
        "langHa": "Hausa",
        "langYo": "Yoruba",
        "langIg": "Igbo",
        "langOm": "Oromo",
        "langSo": "Somali",
        "langMg": "Madagassisch",
        "langZu": "Zulu",
        "langXh": "Xhosa",
        "langTi": "Tigrinya",
        "langKn": "Kannada",
        "langMl": "Malayalam",
        "langOr": "Odia",
        "langLo": "Laotisch",
        "langPs": "Paschtu",
        "langSd": "Sindhi",
        "langKk": "Kasachisch",
        "langUz": "Usbekisch",
        "langAz": "Aserbaidschanisch",
        "langKu": "Kurdisch",
        "langMk": "Mazedonisch",
        "langBe": "Belarussisch",
        "langMt": "Maltesisch",
        "langGd": "Schottisch-Gälisch",
        "langCy": "Walisisch",
        "langHy": "Armenisch",
        "langKa": "Georgisch",
        "langEu": "Baskisch",
        "langTg": "Tadschikisch",
        "langKy": "Kirgisisch",
        "langTk": "Turkmenisch",
        "langBo": "Tibetisch",
        "langIa": "Interlingua",
        "langLa": "Latein",
        "langUs": "Englisch (Amerikanisch)",
        "langNd": "Niederländisch (Niederlande)",
        "langSa": "Sanskrit",
        "langAg": "Altgriechisch",
        "langOn": "Altnordisch",
        "langMi": "Māori",
        "langDt": "Dothraki",
        "langHv": "Hochvalyrisch",
        "langPi": "Pali",
        "langOe": "Altenglisch",
        "langWy": "Klassisches Chinesisch",
        "langBh": "Biblisches Hebräisch",
        "langCu": "Altkirchenslawisch",
    },
    "es": {
        "langAr": "Árabe (árabe estándar moderno)",
        "langEg": "Árabe (egipcio)",
        "langPd": "Árabe (palestino)",
        "langSh": "Árabe (levantino)",
        "langMa": "Árabe (magrebí)",
        "langAe": "Árabe (del Golfo)",
        "langDe": "Alemán",
        "langEs": "Español (España)",
        "langXl": "Español (Latinoamérica)",
        "langFr": "Francés",
        "langIt": "Italiano",
        "langJa": "Japonés",
        "langPt": "Portugués (Portugal)",
        "langBr": "Portugués (Brasil)",
        "langJv": "Javanés",
        "langMn": "Mongol",
        "langSr": "Serbio",
        "langBs": "Bosnio",
        "langGa": "Irlandés (gaélico)",
        "langTr": "Turco",
        "langHi": "Hindi",
        "langNo": "Noruego",
        "langSv": "Sueco",
        "langFi": "Finlandés",
        "langIs": "Islandés",
        "langZh": "Chino mandarín",
        "langTh": "Tailandés",
        "langDa": "Danés",
        "langEl": "Griego",
        "langPl": "Polaco",
        "langUk": "Ucraniano",
        "langRu": "Ruso",
        "langHe": "Hebreo",
        "langRo": "Rumano",
        "langEv": "Élfico (sindarin)",
        "langEo": "Esperanto",
        "langEe": "Estonio",
        "langLv": "Letón",
        "langBn": "Bengalí",
        "langCa": "Catalán",
        "langCs": "Checo",
        "langFa": "Persa",
        "langGu": "Guyaratí",
        "langHu": "Húngaro",
        "langHk": "Cantonés",
        "langId": "Indonesio",
        "langKo": "Coreano",
        "langMr": "Maratí",
        "langMs": "Malayo",
        "langSw": "Suajili",
        "langTa": "Tamil",
        "langTe": "Telugu",
        "langTl": "Filipino",
        "langUr": "Urdu",
        "langVi": "Vietnamita",
        "langWu": "Wu (shanghaiés)",
        "langPa": "Punyabí",
        "langMy": "Birmano",
        "langKm": "Jemer",
        "langNe": "Nepalí",
        "langAf": "Afrikáans",
        "langSi": "Cingalés",
        "langHr": "Croata",
        "langBg": "Búlgaro",
        "langSk": "Eslovaco",
        "langSl": "Esloveno",
        "langSq": "Albanés",
        "langAm": "Amárico",
        "langHa": "Hausa",
        "langYo": "Yoruba",
        "langIg": "Igbo",
        "langOm": "Oromo",
        "langSo": "Somalí",
        "langMg": "Malgache",
        "langZu": "Zulú",
        "langXh": "Xhosa",
        "langTi": "Tigriña",
        "langKn": "Canarés",
        "langMl": "Malayalam",
        "langOr": "Odia",
        "langLo": "Lao",
        "langPs": "Pastún",
        "langSd": "Sindhi",
        "langKk": "Kazajo",
        "langUz": "Uzbeko",
        "langAz": "Azerbaiyano",
        "langKu": "Kurdo",
        "langMk": "Macedonio",
        "langBe": "Bielorruso",
        "langMt": "Maltés",
        "langGd": "Gaélico escocés",
        "langCy": "Galés",
        "langHy": "Armenio",
        "langKa": "Georgiano",
        "langEu": "Vasco",
        "langTg": "Tayiko",
        "langKy": "Kirguís",
        "langTk": "Turcomano",
        "langBo": "Tibetano",
        "langIa": "Interlingua",
        "langLa": "Latín",
        "langUs": "Inglés (americano)",
        "langNd": "Neerlandés (Países Bajos)",
        "langSa": "Sánscrito",
        "langAg": "Griego antiguo",
        "langOn": "Nórdico antiguo",
        "langMi": "Maorí",
        "langDt": "Dothraki",
        "langHv": "Alto valyrio",
        "langPi": "Pali",
        "langOe": "Inglés antiguo",
        "langWy": "Chino clásico",
        "langBh": "Hebreo bíblico",
        "langCu": "Eslavo eclesiástico antiguo",
    },
    "it": {
        "langAr": "Arabo (MSA)",
        "langEg": "Arabo (egiziano)",
        "langPd": "Arabo (palestinese)",
        "langSh": "Arabo (levantino)",
        "langMa": "Arabo (magrebino)",
        "langAe": "Arabo (del Golfo)",
        "langDe": "Tedesco",
        "langEs": "Spagnolo (Spagna)",
        "langXl": "Spagnolo (America Latina)",
        "langFr": "Francese",
        "langIt": "Italiano",
        "langJa": "Giapponese",
        "langPt": "Portoghese (Portogallo)",
        "langBr": "Portoghese (Brasile)",
        "langJv": "Giavanese",
        "langMn": "Mongolo",
        "langSr": "Serbo",
        "langBs": "Bosniaco",
        "langGa": "Irlandese (gaelico)",
        "langTr": "Turco",
        "langHi": "Hindi",
        "langNo": "Norvegese",
        "langSv": "Svedese",
        "langFi": "Finlandese",
        "langIs": "Islandese",
        "langZh": "Cinese mandarino",
        "langTh": "Thailandese",
        "langDa": "Danese",
        "langEl": "Greco",
        "langPl": "Polacco",
        "langUk": "Ucraino",
        "langRu": "Russo",
        "langHe": "Ebraico",
        "langRo": "Rumeno",
        "langEv": "Elfico (sindarin)",
        "langEo": "Esperanto",
        "langEe": "Estone",
        "langLv": "Lettone",
        "langBn": "Bengalese",
        "langCa": "Catalano",
        "langCs": "Ceco",
        "langFa": "Persiano",
        "langGu": "Gujarati",
        "langHu": "Ungherese",
        "langHk": "Cantonese",
        "langId": "Indonesiano",
        "langKo": "Coreano",
        "langMr": "Marathi",
        "langMs": "Malese",
        "langSw": "Swahili",
        "langTa": "Tamil",
        "langTe": "Telugu",
        "langTl": "Filipino",
        "langUr": "Urdu",
        "langVi": "Vietnamita",
        "langWu": "Wu (shanghaiense)",
        "langPa": "Punjabi",
        "langMy": "Birmano",
        "langKm": "Khmer",
        "langNe": "Nepalese",
        "langAf": "Afrikaans",
        "langSi": "Singalese",
        "langHr": "Croato",
        "langBg": "Bulgaro",
        "langSk": "Slovacco",
        "langSl": "Sloveno",
        "langSq": "Albanese",
        "langAm": "Amarico",
        "langHa": "Hausa",
        "langYo": "Yoruba",
        "langIg": "Igbo",
        "langOm": "Oromo",
        "langSo": "Somalo",
        "langMg": "Malgascio",
        "langZu": "Zulu",
        "langXh": "Xhosa",
        "langTi": "Tigrino",
        "langKn": "Kannada",
        "langMl": "Malayalam",
        "langOr": "Odia",
        "langLo": "Lao",
        "langPs": "Pashto",
        "langSd": "Sindhi",
        "langKk": "Kazako",
        "langUz": "Uzbeco",
        "langAz": "Azerbaigiano",
        "langKu": "Curdo",
        "langMk": "Macedone",
        "langBe": "Bielorusso",
        "langMt": "Maltese",
        "langGd": "Gaelico scozzese",
        "langCy": "Gallese",
        "langHy": "Armeno",
        "langKa": "Georgiano",
        "langEu": "Basco",
        "langTg": "Tagico",
        "langKy": "Kirghiso",
        "langTk": "Turkmeno",
        "langBo": "Tibetano",
        "langIa": "Interlingua",
        "langLa": "Latino",
        "langUs": "Inglese (americano)",
        "langNd": "Olandese (Paesi Bassi)",
        "langSa": "Sanscrito",
        "langAg": "Greco antico",
        "langOn": "Norreno",
        "langMi": "Māori",
        "langDt": "Dothraki",
        "langHv": "Alto Valyriano",
        "langPi": "Pali",
        "langOe": "Inglese antico",
        "langWy": "Cinese classico",
        "langBh": "Ebraico biblico",
        "langCu": "Slavo ecclesiastico antico",
    },
    "pt": {
        "langAr": "Árabe (árabe padrão moderno)",
        "langEg": "Árabe (egípcio)",
        "langPd": "Árabe (palestiniano)",
        "langSh": "Árabe (levantino)",
        "langMa": "Árabe (magrebino)",
        "langAe": "Árabe (do Golfo)",
        "langDe": "Alemão",
        "langEs": "Espanhol (Espanha)",
        "langXl": "Espanhol (América Latina)",
        "langFr": "Francês",
        "langIt": "Italiano",
        "langJa": "Japonês",
        "langPt": "Português (Portugal)",
        "langBr": "Português (Brasil)",
        "langJv": "Javanês",
        "langMn": "Mongol",
        "langSr": "Sérvio",
        "langBs": "Bósnio",
        "langGa": "Irlandês (gaélico)",
        "langTr": "Turco",
        "langHi": "Hindi",
        "langNo": "Norueguês",
        "langSv": "Sueco",
        "langFi": "Finlandês",
        "langIs": "Islandês",
        "langZh": "Chinês mandarim",
        "langTh": "Tailandês",
        "langDa": "Dinamarquês",
        "langEl": "Grego",
        "langPl": "Polaco",
        "langUk": "Ucraniano",
        "langRu": "Russo",
        "langHe": "Hebraico",
        "langRo": "Romeno",
        "langEv": "Élfico (sindarin)",
        "langEo": "Esperanto",
        "langEe": "Estónio",
        "langLv": "Letão",
        "langBn": "Bengali",
        "langCa": "Catalão",
        "langCs": "Checo",
        "langFa": "Persa",
        "langGu": "Gujarati",
        "langHu": "Húngaro",
        "langHk": "Cantonês",
        "langId": "Indonésio",
        "langKo": "Coreano",
        "langMr": "Marata",
        "langMs": "Malaio",
        "langSw": "Suaíli",
        "langTa": "Tâmil",
        "langTe": "Telugu",
        "langTl": "Filipino",
        "langUr": "Urdu",
        "langVi": "Vietnamita",
        "langWu": "Wu (Xangainês)",
        "langPa": "Punjabi",
        "langMy": "Birmanês",
        "langKm": "Khmer",
        "langNe": "Nepalês",
        "langAf": "Africâner",
        "langSi": "Cingalês",
        "langHr": "Croata",
        "langBg": "Búlgaro",
        "langSk": "Eslovaco",
        "langSl": "Esloveno",
        "langSq": "Albanês",
        "langAm": "Amárico",
        "langHa": "Hausa",
        "langYo": "Iorubá",
        "langIg": "Igbo",
        "langOm": "Oromo",
        "langSo": "Somali",
        "langMg": "Malgaxe",
        "langZu": "Zulu",
        "langXh": "Xhosa",
        "langTi": "Tigrínia",
        "langKn": "Canarim",
        "langMl": "Malaiala",
        "langOr": "Odia",
        "langLo": "Lao",
        "langPs": "Pastó",
        "langSd": "Sindi",
        "langKk": "Cazaque",
        "langUz": "Usbeque",
        "langAz": "Azeri",
        "langKu": "Curdo",
        "langMk": "Macedónio",
        "langBe": "Bielorrusso",
        "langMt": "Maltês",
        "langGd": "Gaélico escocês",
        "langCy": "Galês",
        "langHy": "Arménio",
        "langKa": "Georgiano",
        "langEu": "Basco",
        "langTg": "Tajique",
        "langKy": "Quirguiz",
        "langTk": "Turcomeno",
        "langBo": "Tibetano",
        "langIa": "Interlíngua",
        "langLa": "Latim",
        "langUs": "Inglês (americano)",
        "langNd": "Neerlandês (Países Baixos)",
        "langSa": "Sânscrito",
        "langAg": "Grego antigo",
        "langOn": "Nórdico antigo",
        "langMi": "Maori",
        "langDt": "Dothraki",
        "langHv": "Alto Valiriano",
        "langPi": "Pali",
        "langOe": "Inglês antigo",
        "langWy": "Chinês clássico",
        "langBh": "Hebraico bíblico",
        "langCu": "Eslavo eclesiástico antigo",
    },
}

SETTINGS_APP_LANGUAGE: dict[str, dict[str, str]] = {
    "de": {
        "settingsAppLanguageEnglish": "Englisch (Britisch)",
        "settingsAppLanguageDutch": "Niederländisch (Flämisch)",
        "settingsAppLanguageLithuanian": "Litauisch",
        "settingsAppLanguageGerman": "Deutsch",
        "settingsAppLanguageSpanish": "Spanisch (Spanien)",
        "settingsAppLanguageItalian": "Italienisch",
        "settingsAppLanguagePortuguese": "Portugiesisch (Portugal)",
    },
    "es": {
        "settingsAppLanguageEnglish": "Inglés (británico)",
        "settingsAppLanguageDutch": "Neerlandés (flamenco)",
        "settingsAppLanguageLithuanian": "Lituano",
        "settingsAppLanguageGerman": "Alemán",
        "settingsAppLanguageSpanish": "Español (España)",
        "settingsAppLanguageItalian": "Italiano",
        "settingsAppLanguagePortuguese": "Portugués (Portugal)",
    },
    "it": {
        "settingsAppLanguageEnglish": "Inglese (britannico)",
        "settingsAppLanguageDutch": "Olandese (fiammingo)",
        "settingsAppLanguageLithuanian": "Lituano",
        "settingsAppLanguageGerman": "Tedesco",
        "settingsAppLanguageSpanish": "Spagnolo (Spagna)",
        "settingsAppLanguageItalian": "Italiano",
        "settingsAppLanguagePortuguese": "Portoghese (Portogallo)",
    },
    "pt": {
        "settingsAppLanguageEnglish": "Inglês (britânico)",
        "settingsAppLanguageDutch": "Neerlandês (flamengo)",
        "settingsAppLanguageLithuanian": "Lituano",
        "settingsAppLanguageGerman": "Alemão",
        "settingsAppLanguageSpanish": "Espanhol (Espanha)",
        "settingsAppLanguageItalian": "Italiano",
        "settingsAppLanguagePortuguese": "Português (Portugal)",
    },
}

# Strings that must not be machine-translated (keep as-is).
KEEP_LITERAL = {
    "Talivo",
    "IPA",
    "Leitner",
    "DELETE",
    "DELETE DATA",
    "A7",
    "A4",
    "CEFR",
    "PDF",
    "AI",
    "MSA",
}

PLACEHOLDER_RE = re.compile(r"\{[a-zA-Z_]+\}")


def protect_placeholders(text: str) -> tuple[str, list[str]]:
    tokens: list[str] = []

    def repl(m: re.Match[str]) -> str:
        tokens.append(m.group(0))
        return f"__PH{len(tokens) - 1}__"

    return PLACEHOLDER_RE.sub(repl, text), tokens


def restore_placeholders(text: str, tokens: list[str]) -> str:
    for i, tok in enumerate(tokens):
        text = text.replace(f"__PH{i}__", tok)
        text = text.replace(f"{{PH{i}}}", tok)  # translator sometimes alters
    return text


def translate_text(text: str, translator: GoogleTranslator) -> str:
    if not text or text.strip() == "":
        return text
    protected, tokens = protect_placeholders(text)
    # Protect brand
    protected = protected.replace("Talivo", "__TALIVO__")
    try:
        out = translator.translate(protected)
    except Exception as e:
        print(f"  WARN translate failed: {e!r} for {text[:60]!r}")
        return text
    out = out.replace("__TALIVO__", "Talivo")
    return restore_placeholders(out, tokens)


def ordered_items(en: dict) -> list[tuple[str, object]]:
    """Preserve en.arb key order (metadata before messages where applicable)."""
    return list(en.items())


def generate_locale(locale: str, target: str, en: dict) -> dict:
    translator = GoogleTranslator(source="en", target=target)
    lang_overrides = LANG_NAMES.get(locale, {})
    settings_overrides = SETTINGS_APP_LANGUAGE.get(locale, {})

    # Collect keys needing machine translation.
    mt_keys: list[str] = []
    mt_values: list[str] = []
    protected_maps: list[list[str]] = []

    for key, value in ordered_items(en):
        if key == "@@locale" or key.startswith("@"):
            continue
        if key in lang_overrides or key in settings_overrides:
            continue
        text = str(value)
        protected, tokens = protect_placeholders(text)
        protected = protected.replace("Talivo", "__TALIVO__")
        mt_keys.append(key)
        mt_values.append(protected)
        protected_maps.append(tokens)

    print(f"  [{locale}] translating {len(mt_keys)} strings in batches...")
    translated: dict[str, str] = {}
    batch_size = 40
    for i in range(0, len(mt_values), batch_size):
        batch = mt_values[i : i + batch_size]
        keys_batch = mt_keys[i : i + batch_size]
        try:
            results = translator.translate_batch(batch)
        except Exception as e:
            print(f"  WARN batch failed {e!r}, falling back to singles")
            results = [translate_text(v, translator) for v in batch]
        for key, raw, tokens in zip(keys_batch, results, protected_maps[i : i + batch_size]):
            text = raw.replace("__TALIVO__", "Talivo")
            translated[key] = restore_placeholders(text, tokens)
        print(f"  [{locale}] {min(i + batch_size, len(mt_keys))}/{len(mt_keys)}")
        time.sleep(0.5)

    out: dict = {"@@locale": locale}
    for key, value in ordered_items(en):
        if key == "@@locale":
            continue
        if key.startswith("@"):
            out[key] = value
        elif key in lang_overrides:
            out[key] = lang_overrides[key]
        elif key in settings_overrides:
            out[key] = settings_overrides[key]
        else:
            out[key] = translated[key]

    return out


def main() -> int:
    only = [a for a in sys.argv[1:] if a in LOCALES]
    locales = {k: v for k, v in LOCALES.items() if not only or k in only}

    with EN_PATH.open(encoding="utf-8") as f:
        en = json.load(f)

    for locale, target in locales.items():
        out_path = L10N_DIR / f"app_{locale}.arb"
        print(f"Generating {out_path.name}...")
        data = generate_locale(locale, target, en)
        with out_path.open("w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
            f.write("\n")
        print(f"  wrote {out_path}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
