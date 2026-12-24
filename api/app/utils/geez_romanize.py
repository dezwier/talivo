"""Amharic and Tigrinya in Latin letters, computed from the Ge'ez spelling.

Every sign is a consonant with a vowel, so the spelling gives the romanization, the same for
every word and the same as the symbol cards (``services/symbol_service/content/am_*.json``).
Two things the spelling does not say: whether a consonant is doubled, and whether a sixth-order
sign is said with its vowel (ə) or bare. An existing romanization (a model's, written as the
word is said) can be passed as a hint and is read for just those two; without one, no consonant
is doubled and a sixth-order sign keeps its ə, except the last sign of a word.
"""
import re
import unicodedata
from typing import Optional

# First sign of a row -> its consonant. A row is seven vowel orders and an eighth, labialised sign.
_ROWS = {
    0x1200: "h", 0x1208: "l", 0x1210: "h", 0x1218: "m", 0x1220: "s", 0x1228: "r", 0x1230: "s",
    0x1238: "sh", 0x1240: "q", 0x1260: "b", 0x1268: "v", 0x1270: "t", 0x1278: "ch", 0x1280: "h",
    0x1290: "n", 0x1298: "ny", 0x12A0: "", 0x12A8: "k", 0x12B8: "h", 0x12C8: "w", 0x12D0: "",
    0x12D8: "z", 0x12E0: "zh", 0x12E8: "y", 0x12F0: "d", 0x1300: "j", 0x1308: "g", 0x1320: "t'",
    0x1328: "ch'", 0x1330: "p'", 0x1338: "ts'", 0x1340: "ts'", 0x1348: "f", 0x1350: "p",
}
# The rows of consonants said with a w (ቈ ኈ ኰ ጐ): they have five signs, not seven.
_W_ROWS = {0x1248: "q", 0x1288: "h", 0x12B0: "k", 0x1310: "g"}
_W_VOWELS = {0: "wä", 2: "wi", 3: "wa", 4: "we", 5: "wə"}
_VOWELS = ("ä", "u", "i", "a", "e", "ə", "o", "wa")
# Rows whose first order is said "a" (the h's and the two vowel carriers).
_A_FIRST = frozenset({0x1200, 0x1210, 0x1280, 0x12A0, 0x12D0})
_PUNCTUATION = {"።": ".", "፣": ",", "፤": ";", "፥": ":", "፡": " ", "፧": "?", "፨": "."}

# How a hint may write each consonant, and each vowel order.
_SAID = {
    "h": ("kh", "ḥ", "ḫ", "h", "x"), "s": ("ś", "s"), "sh": ("sh", "š"),
    "q": ("q", "k'", "k’", "kʼ", "ḳ", "k"), "ch": ("ch", "č", "c"), "ny": ("ny", "ñ", "gn"),
    "": ("'", "’", "ʾ", "ʿ", "ʼ", ""), "zh": ("zh", "ž"), "j": ("j", "ǧ", "dj", "dž"),
    "t'": ("t'", "t’", "tʼ", "ṭ", "t"), "ch'": ("ch'", "ch’", "chʼ", "č'", "č’", "č̣", "c'", "ch", "č"),
    "p'": ("p'", "p’", "pʼ", "p̣", "p"), "ts'": ("ts'", "ts’", "tsʼ", "ṣ", "s'", "ts", "s"),
}
_VOWEL_SAID = ("[äeaēāə]", "[uū]", "[iīï]", "[aā]", "(?:ie|[eēéêä])", "[iəïeɨuŭĭ]?", "[oōô]", "(?:wa|ua|wā|oa)")


def _sign(char: str) -> Optional[tuple[str, str, int]]:
    """(consonant, vowel, order) of one sign; None for a character that is not a known sign."""
    code = ord(char)
    for first, consonant in _W_ROWS.items():
        if first <= code < first + 6:
            vowel = _W_VOWELS.get(code - first)
            return (consonant, vowel, -1) if vowel else None
    first = code - (code - 0x1200) % 8 if 0x1200 <= code <= 0x1357 else None
    if first not in _ROWS:
        return None
    order = code - first
    vowel = "a" if order == 0 and first in _A_FIRST else _VOWELS[order]
    return _ROWS[first], vowel, order


def _is_sign(char: str) -> bool:
    return 0x1200 <= ord(char) <= 0x135A


def _heard(signs: list[tuple[str, str, int]], hint: str) -> Optional[list[tuple[bool, bool]]]:
    """Per sign: (its consonant is doubled, its sixth-order vowel is said), read from ``hint``."""
    parts = []
    for n, (consonant, vowel, order) in enumerate(signs):
        said = "|".join(re.escape(s) for s in _SAID.get(consonant, (consonant,)))
        firsts = "|".join(sorted({re.escape(s[0]) for s in _SAID.get(consonant, (consonant,)) if s}))
        doubled = f"(?P<d{n}>(?:{said}|{firsts})??)" if consonant else f"(?P<d{n}>)"
        if order == -1:
            heard = "w?" + {"wä": "[äea]", "wi": "[iï]", "wa": "[aā]", "we": "[eē]", "wə": "[iəïeu]?"}[vowel]
        elif order == 0 and vowel == "a":
            heard = "[aäeā]"
        else:
            heard = _VOWEL_SAID[order]
        parts.append(f"{doubled}(?:{said})(?P<v{n}>{heard})")
    found = re.fullmatch("".join(parts), hint)
    if not found:
        return None
    return [(bool(found.group(f"d{n}")), bool(found.group(f"v{n}"))) for n in range(len(signs))]


def _word(word: str, hint: Optional[str]) -> Optional[str]:
    signs = [_sign(c) for c in word]
    if any(s is None for s in signs):
        return None
    heard = _heard(signs, hint) if hint else None  # type: ignore[arg-type]
    out = []
    for n, (consonant, vowel, order) in enumerate(signs):  # type: ignore[misc]
        doubled, said = heard[n] if heard else (False, n < len(signs) - 1 or len(signs) == 1)
        if order == 5 or vowel == "wə":
            # A vowel carrier (እ, ዕ) is nothing without its vowel, so it keeps it inside a word.
            keep = said or (consonant == "" and n < len(signs) - 1)
            vowel = vowel if keep else vowel[:-1]
        # A vowel carrier inside a word starts a new syllable: an apostrophe keeps the vowels apart.
        start = "'" if consonant == "" and n > 0 and vowel else consonant
        out.append((consonant[:1] if doubled else "") + start + vowel)
    return "".join(out)


def romanize(text: str, hint: Optional[str] = None) -> Optional[str]:
    """``text`` (Ge'ez script) in Latin letters; None when it has a sign this does not know.

    ``hint`` is a romanization of the same text as it is said: it settles doubled consonants and
    silent sixth-order vowels where it can be read sign by sign, word for word."""
    text = unicodedata.normalize("NFC", text or "").strip()
    if not any(_is_sign(c) for c in text):
        return None
    words = re.findall(r"[\u1200-\u135A]+", text)
    hints: list[Optional[str]] = [None] * len(words)
    if hint:
        clean = unicodedata.normalize("NFC", hint).lower()
        said = [re.sub(r"[^\w'’ʾʿʼ]|[\d_]", "", w) for w in clean.split()]
        said = [w for w in said if w]
        if len(said) == len(words):
            hints = list(said)
    out, at = [], 0
    for piece in re.split(r"([\u1200-\u135A]+)", text):
        if piece and _is_sign(piece[0]):
            word = _word(piece, hints[at])
            at += 1
            if word is None:
                return None
            out.append(word)
        else:
            out.append("".join(_PUNCTUATION.get(c, c) for c in piece))
    return re.sub(r" +", " ", "".join(out)).strip()
