"""
Transcribe Romanized Elvish (Sindarin/Latin script) to Tengwar using Dan Smith encoding.

Output is a string of keyboard characters (1, q, a, #, `, etc.) that the Tengwar Annatar
font (tngani.ttf / TengwarAnnatar) renders as the Ring inscription style script.
Uses "General Use" / Sindarin-style: consonants = tengwa keys, vowels = tehtar (above
previous consonant or on short carrier ` when standalone).
"""
import unicodedata

# Dan Smith key layout (Appendix E): Row I 1,q,a,z; Row II 2,w,s,x; Row III 3,e,d,c; etc.
# Latin consonant -> key(s) that produce the corresponding tengwa in Tengwar Annatar.
_CONSONANT: dict[str, str] = {
    "t": "1",   # tinco
    "p": "q",   # parma
    "c": "a",   # calma
    "k": "a",   # calma
    "q": "z",   # quesse (qu)
    "d": "2",   # ando
    "b": "w",   # umbar
    "g": "s",   # anga
    "f": "e",   # formen
    "s": "8",   # súle
    "v": "v",   # vala
    "j": ".",   # anca
    "l": "j",   # lambe
    "r": "4",   # rómen
    "h": "h",   # hyarmen
    "n": "5",   # númen
    "m": "t",   # malta
    "w": "n",   # wilya
    "y": "y",   # anna
    "z": "8",   # esse (s-like)
    "x": "a8",  # calma + silme (ks)
}
# ng -> ungwe
_CONSONANT["ñ"] = "x"  # optional nasal

# Tehtar (vowel marks) - position above previous consonant in Dan Smith
_TEHTA_ABOVE: dict[str, str] = {
    "a": "#",
    "e": "$",
    "i": "%",
    "o": "^",
    "u": "&",
}
# Accented vowels same as base
_TEHTA_ABOVE["á"] = "#"
_TEHTA_ABOVE["é"] = "$"
_TEHTA_ABOVE["í"] = "%"
_TEHTA_ABOVE["ó"] = "^"
_TEHTA_ABOVE["ú"] = "&"
_TEHTA_ABOVE["ý"] = "y"  # y as consonant (anna)

# Short carrier: used when vowel stands alone or at start
_SHORT_CARRIER = "`"


def _is_vowel(c: str) -> bool:
    return c.lower() in _TEHTA_ABOVE


def _is_consonant(c: str) -> bool:
    return c.lower() in _CONSONANT


def transcribe_to_tengwar(text: str) -> str:
    """
    Transcribe Romanized Elvish (Latin) to Tengwar Annatar (Dan Smith) encoding.

    Produces the character sequence that Tengwar Annatar font renders as Ring-style
    Tengwar. Unmapped characters are omitted; spaces and punctuation are preserved.
    """
    if not text or not text.strip():
        return ""
    result: list[str] = []
    prev_was_consonant = False
    for char in text:
        if char.isspace():
            result.append(char)
            prev_was_consonant = False
            continue
        if unicodedata.category(char).startswith("P") or char in ".,;:!?'\"-":
            result.append(char)
            prev_was_consonant = False
            continue
        low = char.lower()
        if low in _TEHTA_ABOVE:
            tehta = _TEHTA_ABOVE[low]
            if tehta == "y":
                result.append(tehta)
                prev_was_consonant = True
                continue
            if prev_was_consonant:
                result.append(tehta)
            else:
                result.append(_SHORT_CARRIER)
                result.append(tehta)
            prev_was_consonant = False
        elif low in _CONSONANT:
            result.append(_CONSONANT[low])
            prev_was_consonant = True
        else:
            prev_was_consonant = False
    return "".join(result)
