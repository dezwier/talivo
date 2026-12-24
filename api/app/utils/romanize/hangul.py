"""Korean in the Revised Romanization, as it is said: the sound changes between syllables are
written (입니다 = imnida, 같이 = gachi), a tensed consonant is not, and ㅎ after ㄱ ㄷ ㅂ is kept
(축하 = chukha), as the system does in nouns."""
from typing import Optional

_L = ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
_V = ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
_T = ["", "ㄱ", "ㄲ", "ㄳ", "ㄴ", "ㄵ", "ㄶ", "ㄷ", "ㄹ", "ㄺ", "ㄻ", "ㄼ", "ㄽ", "ㄾ", "ㄿ", "ㅀ", "ㅁ", "ㅂ", "ㅄ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
# A final as it ends a syllable.
_END = {**dict.fromkeys("ㄱㄲㅋㄳㄺ", "k"), **dict.fromkeys("ㄴㄵㄶ", "n"), **dict.fromkeys("ㄷㅅㅆㅈㅊㅌㅎ", "t"),
        **dict.fromkeys("ㄹㄼㄽㄾㅀ", "l"), **dict.fromkeys("ㅁㄻ", "m"), **dict.fromkeys("ㅂㅍㅄㄿ", "p"), "ㅇ": "ng", "": ""}
# A final before a vowel: what stays behind, and what starts the next syllable.
_OVER = {"ㄱ": ("", "g"), "ㄲ": ("", "kk"), "ㄳ": ("k", "s"), "ㄴ": ("", "n"), "ㄵ": ("n", "j"), "ㄶ": ("", "n"),
         "ㄷ": ("", "d"), "ㄹ": ("", "r"), "ㄺ": ("l", "g"), "ㄻ": ("l", "m"), "ㄼ": ("l", "b"), "ㄽ": ("l", "s"),
         "ㄾ": ("l", "t"), "ㄿ": ("l", "p"), "ㅀ": ("", "r"), "ㅁ": ("", "m"), "ㅂ": ("", "b"), "ㅄ": ("p", "s"),
         "ㅅ": ("", "s"), "ㅆ": ("", "ss"), "ㅇ": ("ng", ""), "ㅈ": ("", "j"), "ㅊ": ("", "ch"), "ㅋ": ("", "k"),
         "ㅌ": ("", "t"), "ㅍ": ("", "p"), "ㅎ": ("", "")}
_Y = {"i", "ya", "yae", "yeo", "ye", "yo", "yu"}
_NASAL = {"k": "ng", "t": "n", "p": "m"}


def _parts(ch: str) -> Optional[tuple[int, int, str]]:
    code = ord(ch) - 0xAC00
    if not 0 <= code < 11172:
        return None
    return code // 588, (code % 588) // 28, _T[code % 28]


def _join(final: str, lead: int, vowel: str) -> tuple[str, str]:
    """How a final and the syllable start after it are written."""
    onset = _L[lead]
    if not final:
        return "", onset
    if lead == 11:  # a vowel follows: the final is said with it
        stay, over = _OVER[final]
        if vowel in _Y and final in "ㄷㅌㄾ":
            over = "j" if final == "ㄷ" else "ch"
        return stay, over
    end = _END[final]
    if final in "ㅎㄶㅀ":
        end = {"ㅎ": "", "ㄶ": "n", "ㅀ": "l"}[final]
        if onset in ("g", "d", "j"):
            return end, {"g": "k", "d": "t", "j": "ch"}[onset]
        if onset == "n" and final == "ㅎ":
            return "n", "n"
        return end, onset
    if onset in ("n", "m") and end in _NASAL:
        return _NASAL[end], onset
    if onset == "r":
        if end in ("n", "l"):
            return "l", "l"
        return _NASAL.get(end, end), "n"
    if end == "l" and onset == "n":
        return "l", "l"
    return end, onset


def romanize(text: str) -> Optional[str]:
    """``text`` in the Revised Romanization; None when it holds no Hangul."""
    out: list[str] = []
    final = ""
    seen = False
    for ch in text or "":
        parts = _parts(ch)
        if parts is None:
            out.append(_END[final] + ch)
            final = ""
            continue
        seen = True
        lead, vowel, tail = parts
        stay, onset = _join(final, lead, _V[vowel])
        out.append(stay + onset + _V[vowel])
        final = tail
    out.append(_END[final])
    return "".join(out) if seen else None
