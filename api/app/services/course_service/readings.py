"""
How the learned language's texts on a theory card are read in Latin letters ("readings"), for a
learner who cannot read its script yet: which pairs get them, what the model is asked for, and what
the app is sent.

A reading is keyed by its text as the card shows it (no backticks). A language whose script gives
the reading (Hangul, Cyrillic, Greek) is never asked of the model: its readings are computed when
a card is shown. Japanese and Ge'ez are asked (kana do not say where a word ends or which は is
"wa") and then respelled from the script, so every card reads the same; a card made before
readings gets a computed guess. Every other script has the model's reading as it is.
"""
import re
import unicodedata
from functools import lru_cache
from typing import Any, Optional

from app.schemas.course import TheoryCardContent
from app.script_config import COMPUTED_ROMANIZATION, ROMANIZATION, SCRIPTS
from app.utils.romanize import cyrillic, geez, greek, hangul, kana

BLANK = "___"
TEXT_MAX = 80
READING_MAX = 160
ENTRIES_MAX = 120
# Methods that read a text from its script alone.
_FROM_TEXT = frozenset({"hangul", "cyrillic", "greek"})
# Scripts without capitals: a reading is lower case unless its text is a sentence.
_CASELESS = frozenset({"kana", "hangul", "geez"})
_TICKED = re.compile(r"`([^`]+)`")
_SENTENCE_END = tuple(".。!！?？…።؟")


def _code(language: Optional[str]) -> str:
    return (language or "").strip().lower()


def _scripts(code: str) -> set[str]:
    return {name for name, script in SCRIPTS.items() if code in script.languages}


def shows_readings(native: str, learning: str) -> bool:
    """Whether cards of the pair come with readings: the learned language is not written in Latin
    letters, and the learner's own language is not written in the same script."""
    n, t = _code(native), _code(learning)
    if t not in ROMANIZATION or n == t:
        return False
    method = COMPUTED_ROMANIZATION.get(t)
    if method and method == COMPUTED_ROMANIZATION.get(n):
        return False
    return not (_scripts(n) & _scripts(t))


def asked_language(native: str, learning: str) -> Optional[str]:
    """The learned language when the model writes the pair's readings; None when the pair has
    none or code computes them."""
    t = _code(learning)
    if not shows_readings(native, learning) or COMPUTED_ROMANIZATION.get(t) in _FROM_TEXT:
        return None
    return t


def reading_standard(language: str) -> str:
    return ROMANIZATION[_code(language)]


def plain(text: object) -> str:
    """A text as the app shows it: no backticks, no outer space."""
    return str(text or "").replace("`", "").strip()


@lru_cache(maxsize=4096)
def _is_foreign_letter(char: str) -> bool:
    return char.isalpha() and ord(char) > 0x7F and "LATIN" not in unicodedata.name(char, "LATIN")


def is_foreign(text: str) -> bool:
    """Whether the text has a letter that is not a Latin one."""
    return any(_is_foreign_letter(c) for c in text)


_KANA_LAST = re.compile(r"^(.+?)(は|へ|を|でしたか|ですか|でした|です)([、。！？!?,.…」』）)]*)$")
_KANA_WHOLE = frozenset({"はは", "です", "でした", "ですか", "でしたか"})


def _kana_guess(text: str) -> Optional[str]:
    """Kana without a reading to go by (a card made before readings): a は or へ that ends a word
    is the particle, and です is a word of its own. Words are where the text has spaces."""
    chunks = []
    for chunk in text.split():
        match = _KANA_LAST.match(chunk)
        if match and chunk.rstrip("、。！？!?,.…」』）)") not in _KANA_WHOLE:
            chunk = f"{match.group(1)} {match.group(2)}{match.group(3)}"
        chunks.append(chunk)
    reading = kana.romanize(" ".join(chunks))
    if reading is None:
        return None
    reading = re.sub(r"\b([Hh])a\b", lambda m: "Wa" if m.group(1) == "H" else "wa", reading)
    return re.sub(r"\b([Hh])e\b", lambda m: "E" if m.group(1) == "H" else "e", reading)


def _read(method: str, language: str, text: str, hint: Optional[str]) -> Optional[str]:
    if method == "kana":
        return kana.romanize(text, hint=hint) if hint else _kana_guess(text)
    if method == "geez":
        return geez.romanize(text, hint=hint)
    if method == "hangul":
        return hangul.romanize(text)
    if method == "cyrillic":
        return cyrillic.romanize(text, language)
    if method == "greek":
        return greek.romanize(text, language)
    return None


def computed_reading(language: str, text: str, hint: Optional[str] = None) -> Optional[str]:
    """The reading of ``text`` from its script (``hint``: the reading a model gave, read for what
    the script does not say); None when the language's script does not give one, or not for this
    text. A ``___`` stays where it is."""
    code = _code(language)
    method = COMPUTED_ROMANIZATION.get(code)
    text = plain(text)
    if not method or not is_foreign(text):
        return None
    parts = text.split(BLANK)
    hints: list[Optional[str]] = list((hint or "").split(BLANK))
    if len(hints) != len(parts):
        hints = [None] * len(parts)
    out: list[str] = []
    for part, part_hint in zip(parts, hints):
        if not part.strip():
            out.append("")
            continue
        if not is_foreign(part):
            out.append(part.strip())
            continue
        try:
            read = _read(method, code, part.strip(), (part_hint or "").strip() or None)
        except Exception:  # a text the method was not written for shows without a reading
            read = None
        if not read:
            return None
        out.append(read[:1].lower() + read[1:] if method in _CASELESS else read)
    reading = f" {BLANK} ".join(out).strip()
    if method in _CASELESS and text.rstrip("\"'」』）)”").endswith(_SENTENCE_END):
        reading = reading[:1].upper() + reading[1:]
    return reading or None


def _ticked(*texts: object) -> list[str]:
    return [found for text in texts for found in _TICKED.findall(str(text or ""))]


def _unique(texts: list[Any]) -> list[str]:
    seen: dict[str, None] = {}
    for text in texts:
        if isinstance(text, (str, int, float)) and not isinstance(text, bool):
            shown = plain(text)
            if shown and is_foreign(shown):
                seen.setdefault(shown)
    return list(seen)


def content_texts(content: TheoryCardContent) -> list[str]:
    """The texts of a card's faces a reading is shown for: the examples, the table's cells and the
    forms in backticks in the rule."""
    cells = [cell for row in content.table.rows for cell in row] if content.table else []
    examples = [example.text for example in content.examples]
    return _unique(examples + cells + _ticked(content.rule, *examples, *cells))


def question_texts(prompt: str, explain: str, payload: dict[str, Any]) -> list[str]:
    """The texts of one question a reading is shown for: its choices, pairs, tokens, sentence and
    answer, and the forms in backticks in them, the prompt and the explanation."""
    texts: list[Any] = []
    for choice in payload.get("choices") or []:
        if isinstance(choice, dict):
            texts.append(choice.get("text"))
    for pair in payload.get("pairs") or []:
        if isinstance(pair, dict):
            texts += [pair.get("left"), pair.get("right")]
    texts += payload.get("tokens") or []
    correct = payload.get("correct")
    texts += correct if isinstance(correct, list) else [correct]
    texts.append(payload.get("sentence"))
    return _unique(texts + _ticked(prompt, explain, *[t for t in texts if isinstance(t, str)]))


def given_readings(raw: object) -> dict[str, str]:
    """A model's ``readings`` by plain text; entries that are not text, too long or over the count
    are dropped."""
    out: dict[str, str] = {}
    if not isinstance(raw, dict):
        return out
    for text, reading in raw.items():
        key, value = plain(text), plain(reading)
        if key and value and len(key) <= TEXT_MAX and len(value) <= READING_MAX and len(out) < ENTRIES_MAX:
            out.setdefault(key, value)
    return out


def stored_readings(given: dict[str, str], language: str, texts: list[str]) -> dict[str, str]:
    """What is kept of a model's readings: those of the card's own ``texts``, respelled from the
    script where it gives the reading."""
    out: dict[str, str] = {}
    for text in texts:
        reading = given.get(text)
        if reading and reading != text:
            out[text] = computed_reading(language, text, hint=reading) or reading
    return out


def shown_readings(stored: dict[str, str], language: str, texts: list[str]) -> dict[str, str]:
    """The readings the app gets for ``texts``: the stored one, else the computed one."""
    out: dict[str, str] = {}
    for text in texts:
        reading = stored.get(text) or computed_reading(language, text)
        if reading:
            out[text] = reading
    return out
