"""The symbol decks, read from ``content/<language>_<deck>.json`` once per process.

A language has symbols when at least one file exists for it (or names it in ``also_for``). A
symbol's ``key`` is its stable id (a user's deck and the app refer to it) and is unique within a
language. How each script's decks are made, and which scripts have any, is in
``app/script_config`` (a deck's ``script_code`` must be a live script there)."""
import json
from functools import lru_cache
from pathlib import Path
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

from app.script_config import SCRIPTS

CONTENT_DIR = Path(__file__).parent / "content"


class _Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)


class SymbolExample(_Strict):
    """A word that uses the symbol, in the deck's ``example_script``."""
    text: str = Field(min_length=1)
    romanization: str = Field(min_length=1)
    # Where the symbol is in the word (the index of its character in ``text``), for a symbol
    # that looks different inside a word (an Arabic letter's joined shapes): the app colours it.
    mark: Optional[int] = Field(default=None, ge=0)


class Symbol(_Strict):
    key: str = Field(min_length=1, max_length=64)
    symbol: str = Field(min_length=1)
    romanization: str = Field(min_length=1)
    label: Optional[str] = None
    # What is spoken for it when its own character would not be read well (a letter's name, a
    # consonant inside a syllable); by default the symbol itself.
    say: Optional[str] = None
    # Other characters a drawing may be read as and still count (look-alikes, the large form).
    accept: tuple[str, ...] = ()
    # No sound of its own: it has no audio.
    silent: bool = False
    example: Optional[SymbolExample] = None


class SymbolGroup(_Strict):
    key: str = Field(min_length=1)
    kind: str = Field(min_length=1)
    symbols: tuple[Symbol, ...] = Field(min_length=1)


class Deck(_Strict):
    language: str = Field(min_length=2, max_length=2)
    # Other languages the same deck serves as it is (the spoken varieties of Arabic).
    also_for: tuple[str, ...] = ()
    deck: str = Field(min_length=1)
    order: int
    name: str = Field(min_length=1)
    script_code: str = Field(min_length=1)
    # The script (``script.code``) the examples' text is stored in, for their meaning.
    example_script: str = Field(min_length=1)
    # Its symbols are pieces of joined writing (an Arabic letter's shape at the start, in the
    # middle or at the end of a word): no handwriting model reads one, so a lesson traces it
    # where it would have it drawn from memory.
    trace_only: bool = False
    groups: tuple[SymbolGroup, ...] = Field(min_length=1)

    @property
    def symbols(self) -> list[Symbol]:
        return [s for group in self.groups for s in group.symbols]


def load_deck(path: Path) -> Deck:
    """One file as a deck; raises ``ValueError`` when its shape or its name is wrong."""
    deck = Deck.model_validate(json.loads(path.read_text(encoding="utf-8")))
    if path.stem != f"{deck.language}_{deck.deck}":
        raise ValueError(f"{path.name}: holds {deck.language}_{deck.deck}")
    script = SCRIPTS.get(deck.script_code)
    if script is None or script.status != "live":
        raise ValueError(f"{path.name}: {deck.script_code} is not a live script in script_config")
    for s in deck.symbols:
        if s.example and s.example.mark is not None and s.example.mark >= len(s.example.text):
            raise ValueError(f"{path.name}: {s.key} marks a letter its example does not have")
    group_keys = [g.key for g in deck.groups]
    if len(set(group_keys)) != len(group_keys):
        raise ValueError(f"{path.name}: a group key is used twice")
    return deck


def load_all(directory: Path = CONTENT_DIR) -> dict[str, tuple[Deck, ...]]:
    """Every deck in ``directory`` per language, in deck order; raises ``ValueError`` on a file
    that is not valid or a symbol key used twice in a language."""
    by_language: dict[str, list[Deck]] = {}
    for path in sorted(directory.glob("*.json")):
        deck = load_deck(path)
        for language in (deck.language, *deck.also_for):
            by_language.setdefault(language, []).append(deck)
    for language, decks in by_language.items():
        keys = [s.key for deck in decks for s in deck.symbols]
        twice = sorted({k for k in keys if keys.count(k) > 1})
        if twice:
            raise ValueError(f"{language}: symbol keys used twice: {', '.join(twice)}")
        decks.sort(key=lambda d: (d.order, d.deck))
    return {language: tuple(decks) for language, decks in by_language.items()}


@lru_cache(maxsize=1)
def _decks() -> dict[str, tuple[Deck, ...]]:
    return load_all()


@lru_cache(maxsize=1)
def _symbols() -> dict[tuple[str, str], Symbol]:
    return {(language, s.key): s for language, decks in _decks().items() for d in decks for s in d.symbols}


@lru_cache(maxsize=1)
def _shared_keys() -> dict[tuple[str, str], str]:
    return {
        (language, s.key): f"{d.script_code}/{d.deck}/{s.symbol}/{s.romanization}"
        for language, decks in _decks().items() for d in decks for s in d.symbols
    }


def shared_key(language: str, key: str) -> Optional[str]:
    """What the symbol is, whatever the language: its script, deck, character and sound. Two
    languages that write the same sound the same way (Russian and Bulgarian а, Arabic and Persian
    ب) give the same answer, so a learner's progress on it counts in both; a letter that sounds
    different (г: g in Russian, h in Ukrainian) is another card. None for an unknown symbol."""
    return _shared_keys().get((_code(language), key))


def shared_keys(language: str) -> dict[str, str]:
    """Symbol key -> shared key, for every symbol of the language."""
    code = _code(language)
    return {key: shared for (lang, key), shared in _shared_keys().items() if lang == code}


def _code(language: str) -> str:
    return (language or "").strip().lower()


def decks_for(language: str) -> list[Deck]:
    return list(_decks().get(_code(language), ()))


def has_symbols(language: str) -> bool:
    return _code(language) in _decks()


def symbol(language: str, key: str) -> Optional[Symbol]:
    return _symbols().get((_code(language), key))
