"""The symbol decks, read from ``content/<language>_<deck>.json`` once per process.

A language has symbols when at least one file exists for it. A symbol's ``key`` is its stable id
(a user's deck and the app refer to it) and is unique within a language."""
import json
from functools import lru_cache
from pathlib import Path
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

CONTENT_DIR = Path(__file__).parent / "content"


class _Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)


class SymbolExample(_Strict):
    """A word that uses the symbol, in the deck's ``example_script``."""
    text: str = Field(min_length=1)
    romanization: str = Field(min_length=1)


class Symbol(_Strict):
    key: str = Field(min_length=1, max_length=64)
    symbol: str = Field(min_length=1)
    romanization: str = Field(min_length=1)
    label: Optional[str] = None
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
    deck: str = Field(min_length=1)
    order: int
    name: str = Field(min_length=1)
    script_code: str = Field(min_length=1)
    # The script (``script.code``) the examples' text is stored in, for their meaning.
    example_script: str = Field(min_length=1)
    groups: tuple[SymbolGroup, ...] = Field(min_length=1)

    @property
    def symbols(self) -> list[Symbol]:
        return [s for group in self.groups for s in group.symbols]


def load_deck(path: Path) -> Deck:
    """One file as a deck; raises ``ValueError`` when its shape or its name is wrong."""
    deck = Deck.model_validate(json.loads(path.read_text(encoding="utf-8")))
    if path.stem != f"{deck.language}_{deck.deck}":
        raise ValueError(f"{path.name}: holds {deck.language}_{deck.deck}")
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
        by_language.setdefault(deck.language, []).append(deck)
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


def _code(language: str) -> str:
    return (language or "").strip().lower()


def decks_for(language: str) -> list[Deck]:
    return list(_decks().get(_code(language), ()))


def has_symbols(language: str) -> bool:
    return _code(language) in _decks()


def symbol(language: str, key: str) -> Optional[Symbol]:
    return _symbols().get((_code(language), key))
