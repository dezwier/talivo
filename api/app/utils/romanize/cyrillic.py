"""Cyrillic in Latin letters, letter by letter, in the standard of each language
(``app/script_config/romanization.yaml``)."""
import unicodedata
from typing import Optional

_BASE = {"а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ж": "zh", "з": "z", "и": "i", "й": "y",
         "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
         "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch", "ъ": "ʺ", "ы": "y", "ь": "ʹ",
         "э": "e", "ю": "yu", "я": "ya", "ё": "yo"}
_TABLES = {
    "ru": {},
    "uk": {"г": "h", "ґ": "g", "и": "y", "і": "i", "ї": "yi", "є": "ye", "ʼ": "ʼ", "'": "ʼ", "’": "ʼ"},
    "be": {"г": "h", "ґ": "g", "е": "ye", "і": "i", "ў": "w", "ʼ": "ʼ", "'": "ʼ", "’": "ʼ"},
    "bg": {"х": "h", "щ": "sht", "ъ": "a", "ь": "y"},
    "mk": {"ѓ": "gj", "ѕ": "dz", "ј": "j", "љ": "lj", "њ": "nj", "ќ": "kj", "х": "h", "ц": "c", "џ": "dzh"},
    "kk": {"ә": "ä", "ғ": "gh", "қ": "q", "ң": "ng", "ө": "ö", "ұ": "ū", "ү": "ü", "һ": "h", "і": "i"},
    "ky": {"ң": "ng", "ө": "ö", "ү": "ü", "ж": "j"},
    "tg": {"ғ": "gh", "ӣ": "ī", "қ": "q", "ӯ": "ū", "ҳ": "h", "ҷ": "j", "ъ": "ʼ"},
    "mn": {"ө": "ö", "ү": "ü", "ж": "j", "й": "i", "е": "ye", "ь": "i", "ъ": ""},
    "cu": {"ж": "ž", "ѕ": "dz", "і": "i", "ї": "i", "й": "j", "ѹ": "u", "ꙋ": "u", "х": "x", "ѡ": "o", "ѿ": "ot",
           "ц": "c", "ч": "č", "ш": "š", "щ": "št", "ъ": "ŭ", "ь": "ĭ", "ѣ": "ě", "ю": "ju", "я": "ja", "ꙗ": "ja",
           "ѥ": "je", "ѧ": "ę", "ѩ": "ję", "ѫ": "ǫ", "ѭ": "jǫ", "ѯ": "ks", "ѱ": "ps", "ѳ": "th", "ѵ": "i",
           "є": "e", "ꙁ": "z", "ꙃ": "dz", "ꙑ": "y", "ё": "jo", "э": "e"},
}
# Russian and Tajik write е as "ye" where it starts a syllable.
_YE = {"ru", "tg"}
_VOWELS = set("аеёиоуыэюяіїєөүұәӣӯ")
_HUSH = set("жчшщ")
# Marks over a letter that are part of it (й, ё, ї, ў, ӣ, ӯ, ѓ, ќ); any other is an accent and is dropped.
_KEPT = {"й", "ё", "ї", "ў", "ӣ", "ӯ", "ѓ", "ќ", "ѷ"}


def _letters(text: str) -> str:
    out = []
    for ch in unicodedata.normalize("NFC", text):
        if ch.lower() in _KEPT:
            out.append(ch)
            continue
        out.append("".join(c for c in unicodedata.normalize("NFD", ch) if unicodedata.category(c) != "Mn" or c == "\u0306" or c == "\u0308"))
    return unicodedata.normalize("NFC", "".join(out))


def romanize(text: str, language: str) -> Optional[str]:
    """``text`` in the Latin letters of ``language``'s standard; None for a language without a
    table, a text without Cyrillic, or a letter the table does not know."""
    table = _TABLES.get((language or "").strip().lower())
    if table is None:
        return None
    table = {**_BASE, **table}
    letters = _letters(text or "")
    out: list[str] = []
    seen = capital = False
    for i, ch in enumerate(letters):
        low = ch.lower()
        if "\u0400" <= low <= "\u052f" or "\ua640" <= low <= "\ua69f":
            if low not in table:
                return None
            seen = True
            before = letters[i - 1].lower() if i else ""
            if low == "о" and i + 1 < len(letters) and letters[i + 1].lower() == "у" and language == "cu":
                capital = ch != low
                continue  # оу is one letter: the у writes it
            piece = table[low]
            if low == "ѵ" and before in _VOWELS:
                piece = "v"  # ѵ after a vowel is said v (аѵгоустъ)
            if low == "е" and language in _YE and (not before.isalpha() or before in _VOWELS or before in "йъь"):
                piece = "ye"
            if low == "ё" and before in _HUSH:
                piece = "o"
            if language == "bg" and low == "я" and before == "и" and (i + 1 == len(letters) or not letters[i + 1].isalpha()):
                piece = "a"  # -ия is written -ia
            out.append(piece.capitalize() if ch != low or capital else piece)
            capital = False
        elif low in table:
            out.append(table[low])
        else:
            out.append(ch)
    return "".join(out) if seen else None
