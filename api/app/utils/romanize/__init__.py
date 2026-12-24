"""A word written in Latin letters, computed from its own script (see
``app/script_config/romanization.yaml``): one spelling for every card of a language."""
from typing import Optional

from app.utils.romanize import cyrillic, geez, greek, hangul, kana

# The method named in romanization.yaml -> the scripts (``script.code``) it reads, first found.
SOURCES = {
    "geez": ("geez",),
    "kana": ("hiragana", "kanji"),
    "hangul": ("hangul",),
    "cyrillic": ("cyrillic",),
    "greek": ("greek",),
}


def respell(method: str, language: str, texts: dict[str, str], hint: Optional[str] = None) -> Optional[str]:
    """The romanization of a word whose texts by script code are ``texts``; ``hint`` is the
    romanization it has (read for what the script does not say). None when it cannot be told."""
    source = next((texts[code] for code in SOURCES.get(method, ()) if texts.get(code)), None)
    if not source:
        return None
    if method == "geez":
        return geez.romanize(source, hint=hint)
    if method == "kana":
        return kana.romanize(source, hint=hint, written=texts.get("kanji"))
    if method == "hangul":
        return hangul.romanize(source)
    if method == "cyrillic":
        return cyrillic.romanize(source, language)
    if method == "greek":
        return greek.romanize(source, language)
    return None
