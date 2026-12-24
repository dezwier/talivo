"""Japanese in Hepburn with macrons, from its kana.

Kana do not say where a word ends, whether は is the particle "wa", or whether two vowels are one
long sound or two (思う = omou, but 動物 = dōbutsu). The first two are read from the romanization
the word has (``hint``); the third from how the word is written (``written``): a う right after
a kanji is a verb's ending, never the second half of a long vowel."""
import re
import unicodedata
from typing import Optional

_ROWS = {
    "あ": "a", "い": "i", "う": "u", "え": "e", "お": "o",
    "か": "ka", "き": "ki", "く": "ku", "け": "ke", "こ": "ko", "が": "ga", "ぎ": "gi", "ぐ": "gu", "げ": "ge", "ご": "go",
    "さ": "sa", "し": "shi", "す": "su", "せ": "se", "そ": "so", "ざ": "za", "じ": "ji", "ず": "zu", "ぜ": "ze", "ぞ": "zo",
    "た": "ta", "ち": "chi", "つ": "tsu", "て": "te", "と": "to", "だ": "da", "ぢ": "ji", "づ": "zu", "で": "de", "ど": "do",
    "な": "na", "に": "ni", "ぬ": "nu", "ね": "ne", "の": "no",
    "は": "ha", "ひ": "hi", "ふ": "fu", "へ": "he", "ほ": "ho", "ば": "ba", "び": "bi", "ぶ": "bu", "べ": "be", "ぼ": "bo",
    "ぱ": "pa", "ぴ": "pi", "ぷ": "pu", "ぺ": "pe", "ぽ": "po",
    "ま": "ma", "み": "mi", "む": "mu", "め": "me", "も": "mo", "や": "ya", "ゆ": "yu", "よ": "yo",
    "ら": "ra", "り": "ri", "る": "ru", "れ": "re", "ろ": "ro", "わ": "wa", "ゐ": "i", "ゑ": "e", "を": "o", "ゔ": "vu",
    "ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o", "ゃ": "ya", "ゅ": "yu", "ょ": "yo", "ゎ": "wa",
}
_STEMS = {"き": "ky", "ぎ": "gy", "し": "sh", "じ": "j", "ち": "ch", "ぢ": "j", "に": "ny", "ひ": "hy", "び": "by",
          "ぴ": "py", "み": "my", "り": "ry"}
_PAIRS = {k + s: stem + v for k, stem in _STEMS.items() for s, v in (("ゃ", "a"), ("ゅ", "u"), ("ょ", "o"))}
_PAIRS.update({"ふぁ": "fa", "ふぃ": "fi", "ふぇ": "fe", "ふぉ": "fo", "てぃ": "ti", "でぃ": "di", "とぅ": "tu", "どぅ": "du",
               "うぃ": "wi", "うぇ": "we", "うぉ": "wo", "しぇ": "she", "じぇ": "je", "ちぇ": "che", "つぁ": "tsa",
               "つぃ": "tsi", "つぇ": "tse", "つぉ": "tso", "ゔぁ": "va", "ゔぃ": "vi", "ゔぇ": "ve", "ゔぉ": "vo",
               "でゅ": "dyu", "てゅ": "tyu", "ふゅ": "fyu"})
_MACRON = {"a": "ā", "i": "ī", "u": "ū", "e": "ē", "o": "ō"}
_PUNCT = {"、": ",", "。": ".", "！": "!", "？": "?", "，": ",", "．": ".", "：": ":", "；": ";", "…": "…",
          ",": ",", ".": ".", "!": "!", "?": "?", ":": ":", ";": ";"}
_OPEN, _CLOSE = "「『（(“", "」』）)”"
_PARTICLES = {"は": "wa", "へ": "e"}
# Other ways the same kana is written in Latin letters (read in a hint, never written).
_ALSO = (("shi", "si"), ("chi", "ti"), ("tsu", "tu"), ("fu", "hu"), ("ji", "zi"), ("ji", "di"), ("zu", "du"),
         ("sh", "sy"), ("ch", "ty"), ("j", "zy"), ("j", "jy"))


def _hira(text: str) -> str:
    return "".join(chr(ord(c) - 0x60) if "ァ" <= c <= "ヶ" else c for c in unicodedata.normalize("NFKC", text))


def _is_kana(c: str) -> bool:
    return "ぁ" <= c <= "ゖ" or c == "ー"


def _units(text: str) -> Optional[list[tuple[str, str, str]]]:
    """The text as (kind, kana, Latin letters); None when it holds a letter that is no kana."""
    units: list[tuple[str, str, str]] = []
    i = 0
    while i < len(text):
        c = text[i]
        two = text[i:i + 2]
        if two in _PAIRS:
            units.append(("kana", two, _PAIRS[two]))
            i += 2
            continue
        if c == "っ":
            units.append(("stop", c, ""))
        elif c == "ん":
            units.append(("n", c, "n"))
        elif c == "ー":
            units.append(("long", c, ""))
        elif c in _ROWS:
            units.append(("kana", c, _ROWS[c]))
        elif c.isalpha() and not c.isascii():
            return None
        else:
            units.append(("other", c, c))
        i += 1
    return units


def _spellings(kind: str, kana: str, latin: str) -> str:
    if kind == "stop":
        return "[a-z]?"
    if kind == "n":
        return "(?:n|m)"
    if kind == "long":
        return "[aeiou]?"
    if kind == "other":
        return re.escape(latin.lower()) + "?" if latin.isalnum() else ""
    options = [latin]
    for a, b in _ALSO:
        if latin.startswith(a):
            options.append(b + latin[len(a):])
    if kana in _PARTICLES:
        options.append(_PARTICLES[kana])
    if kana == "を":
        options.append("wo")
    if latin in _MACRON:  # a vowel that only lengthens the one before may not be written
        options += ["o", ""] if latin == "u" else [""]
    return "(?:" + "|".join(options) + ")"


def _read_hint(units: list, hint: str) -> Optional[tuple[set[int], set[int], set[int]]]:
    """From the romanization a word has: before which units a word starts, which は and へ are
    particles, and which vowels it wrote out. None when it does not read as these kana."""
    plain = "".join(c for c in unicodedata.normalize("NFD", hint.lower()) if unicodedata.category(c) != "Mn")
    plain = re.sub(r"[-'’ʼ]", "", plain)
    plain = re.sub(r"[^a-z0-9]+", " ", plain).strip()
    # A space is read with the unit after it; a unit that may be unwritten takes none it need not.
    spelled = [_spellings(*u) for u in units]
    pattern = "".join(f"( *{'?' if re.fullmatch(x, '') else ''})({x})" for x in spelled) + " *"
    try:
        match = re.fullmatch(pattern, plain)
    except re.error:
        return None
    if match is None:
        return None
    starts, particles, written_out = set(), set(), set()
    for i, (kind, kana, latin) in enumerate(units):
        gap, said = match.group(2 * i + 1), match.group(2 * i + 2)
        if gap and i and said:
            starts.add(i)
        if kana in _PARTICLES and said == _PARTICLES[kana]:
            particles.add(i)
        if kind == "kana" and latin in _MACRON and said == latin:
            written_out.add(i)
    return starts, particles, written_out


def _verb_endings(kana: str, written: Optional[str]) -> set[int]:
    """Where in ``kana`` a う stands that follows a kanji in ``written``."""
    if not written:
        return set()
    keep = lambda s: [(i, c) for i, c in enumerate(s) if c.isalnum() or c == "ー"]  # noqa: E731
    w = [c for _, c in keep(_hira(written))]
    k = keep(kana)
    parts, was_kanji, marked = [], False, 0
    for c in w:
        if _is_kana(c):
            if c == "う" and was_kanji:
                marked += 1
                parts.append(f"(?P<u{marked}>う)")
            else:
                parts.append(re.escape(c))
            was_kanji = False
        elif not was_kanji:
            parts.append(".+?")
            was_kanji = True
    if not marked:
        return set()
    match = re.fullmatch("".join(parts), "".join(c for _, c in k))
    if match is None:
        return set()
    return {k[match.start(f"u{n}")][0] for n in range(1, marked + 1)}


def romanize(text: str, hint: Optional[str] = None, written: Optional[str] = None) -> Optional[str]:
    """``text`` (kana) in Hepburn. None when it is not all kana, or when it is several words and
    ``hint`` cannot be read for where they end."""
    kana = _hira((text or "").strip())
    units = _units(kana)
    if not units or not any(kind != "other" for kind, _, _ in units):
        return None
    read = _read_hint(units, hint) if hint else None
    if hint and read is None and re.search(r"\w[\s-]+\w", hint.strip()):
        return None
    starts, particles, written_out = read or (set(), set(), set())
    verbs = _verb_endings(kana, written)

    out: list[str] = []
    word: list[str] = []
    state = {"vowel": "", "stop": False}
    position = 0

    def flush() -> None:
        if word:
            if out and out[-1][-1:] not in ("", " ", "“", "("):
                out.append(" ")
            out.append("".join(word))
            word.clear()
        state["vowel"], state["stop"] = "", False

    for i, (kind, source, latin) in enumerate(units):
        at = position
        position += len(source)
        if i in starts:
            flush()
        if kind == "other":
            flush()
            if source in _PUNCT:
                out.append(_PUNCT[source])
            elif source in _OPEN:
                out.append(" “" if out else "“")
            elif source in _CLOSE:
                out.append("”")
            elif source.isalnum():
                word.append(source)
            continue
        if kind == "stop":
            state["stop"] = True
            continue
        if kind == "long":
            if state["vowel"] and word and word[-1][-1:] == state["vowel"]:
                word[-1] = word[-1][:-1] + _MACRON[state["vowel"]]
            continue
        if kind == "n":
            nxt = units[i + 1] if i + 1 < len(units) and i + 1 not in starts else None
            word.append("n'" if nxt and nxt[0] == "kana" and nxt[2][0] in "aiueoy" else "n")
            state["vowel"], state["stop"] = "", False
            continue
        particle = i in particles or source == "を"
        if source == "を":
            flush()
        if i in particles:
            latin = _PARTICLES[source]
        last = state["vowel"]
        merges = (
            not particle and latin in _MACRON and last and word and word[-1][-1:] == last
            and ((latin == "u" and last in "ou" and at not in verbs) or (latin == last and latin in "oe")
                 or (latin == "a" and last == "a" and i not in written_out))
        )
        if merges:
            word[-1] = word[-1][:-1] + _MACRON[last]
            state["vowel"] = ""
            continue
        if state["stop"] and latin[0] not in "aiueo":
            latin = ("t" if latin.startswith("ch") else latin[0]) + latin
        word.append(latin)
        state["vowel"], state["stop"] = latin[-1], False
        if particle and read is not None:
            flush()  # a particle is a word of its own
    flush()
    result = re.sub(r"\s+([,.!?:;”])", r"\1", "".join(out)).strip()
    result = re.sub(r"([,.!?:;…])(?=[^\s,.!?:;…”])", r"\1 ", result)
    return re.sub(r"(^|[.!?]\s+)([a-zāīūēō])", lambda m: m.group(1) + m.group(2).upper(), result) or None
