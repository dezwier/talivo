"""Greek in Latin letters: Modern Greek as it is said, with its stress, Ancient Greek letter by letter with its
long vowels and rough breathing (``app/script_config/romanization.yaml``)."""
import unicodedata
from typing import Optional

_ROUGH, _DIERESIS, _SUBSCRIPT = "\u0314", "\u0308", "\u0345"
_ACCENTS = {"\u0301", "\u0300", "\u0342"}
_VOWELS = set("αεηιουω")

_EL = {"α": "a", "β": "v", "γ": "g", "δ": "d", "ε": "e", "ζ": "z", "η": "i", "θ": "th", "ι": "i", "κ": "k",
       "λ": "l", "μ": "m", "ν": "n", "ξ": "x", "ο": "o", "π": "p", "ρ": "r", "σ": "s", "ς": "s", "τ": "t",
       "υ": "i", "φ": "f", "χ": "ch", "ψ": "ps", "ω": "o"}
_EL_PAIRS = {"αι": "ai", "ει": "ei", "οι": "oi", "ου": "ou", "υι": "ii"}
_EL_VOICED = set("αεηιουωβγδζλμνρ")
_AG = {**_EL, "β": "b", "η": "ē", "υ": "y", "φ": "ph", "χ": "kh", "ω": "ō"}
_AG_PAIRS = {"αι": "ai", "ει": "ei", "οι": "oi", "υι": "yi", "αυ": "au", "ευ": "eu", "ηυ": "ēu", "ου": "ou"}


def _split(text: str) -> list[tuple[str, str, bool]]:
    """Every character as (its letter in lower case, its marks, whether it was a capital)."""
    out: list[tuple[str, str, bool]] = []
    for ch in unicodedata.normalize("NFD", text):
        if unicodedata.category(ch) == "Mn" and out:
            base, marks, upper = out[-1]
            out[-1] = (base, marks + ch, upper)
        else:
            out.append((ch.lower(), "", ch != ch.lower()))
    return out


def _pair(chars: list, i: int) -> bool:
    """Whether the vowels at i and i + 1 are written as one sound."""
    if i + 1 >= len(chars):
        return False
    return _DIERESIS not in chars[i + 1][1] and not (set(chars[i][1]) & _ACCENTS)


_ACUTE = {"a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú"}


def _stress(piece: str) -> str:
    """The piece with its stress written: on its last vowel (ού = oú), or its only one (αύ = áf)."""
    for at in range(len(piece) - 1, -1, -1):
        if piece[at] in _ACUTE:
            return piece[:at] + _ACUTE[piece[at]] + piece[at + 1:]
    return piece


def romanize(text: str, language: str) -> Optional[str]:
    """``text`` in Latin letters ("el" modern, "ag" ancient); None without Greek letters."""
    ancient = (language or "").strip().lower() == "ag"
    letters, pairs = (_AG, _AG_PAIRS) if ancient else (_EL, _EL_PAIRS)
    chars = _split(text or "")
    out: list[str] = []
    seen = False
    i = 0
    while i < len(chars):
        low, marks, upper = chars[i]
        if low not in letters:
            out.append(low.upper() if upper else low)
            i += 1
            continue
        seen = True
        nxt = chars[i + 1][0] if i + 1 < len(chars) else ""
        start = i == 0 or chars[i - 1][0] not in letters
        used = 1
        two = low + nxt
        if two in pairs and _pair(chars, i):
            piece, used = pairs[two], 2
        elif not ancient and low in "αεη" and nxt == "υ" and _pair(chars, i):
            after = chars[i + 2][0] if i + 2 < len(chars) else ""
            piece, used = letters[low] + ("v" if after in _EL_VOICED else "f"), 2
        elif low == "γ" and nxt in ("γ", "κ", "ξ", "χ"):
            if not ancient and nxt == "κ":
                piece, used = ("g" if start else "gk"), 2
            else:
                piece = "n"
        elif not ancient and two == "μπ" and start:
            piece, used = "b", 2
        elif not ancient and two == "ντ" and start:
            piece, used = "d", 2
        else:
            piece = letters[low]
        if not ancient and ("\u0301" in marks or (used == 2 and "\u0301" in chars[i + 1][1])):
            piece = _stress(piece)
        if ancient:
            rough = _ROUGH in marks or (used == 2 and _ROUGH in chars[i + 1][1])
            if rough:
                piece = "rh" if low == "ρ" else "h" + piece
            if _SUBSCRIPT in marks:
                piece += "i"
        out.append(piece.capitalize() if upper else piece)
        i += used
    return "".join(out) if seen else None
