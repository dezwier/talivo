"""Native–learning pair identity for grammar catalogs."""
from __future__ import annotations

from dataclasses import dataclass

from sqlalchemy import select
from sqlmodel import Session

from app.models.grammar_catalog import GrammarCatalog

_PAIR_ERROR = (
    "grammar catalog pair must be '{{native}}-{{learning}}' "
    "(two 2-letter codes, e.g. en-it); got {stem!r}"
)


@dataclass(frozen=True)
class GrammarPair:
    """One native–learning language combination."""

    native: str
    learning: str

    @property
    def stem(self) -> str:
        return f"{self.native}-{self.learning}"


def format_grammar_pair_stem(native: str, learning: str) -> str:
    return f"{native.strip().lower()}-{learning.strip().lower()}"


def parse_grammar_pair_stem(stem: str) -> GrammarPair:
    """Parse `{native}-{learning}` (filename stem or CLI pair)."""
    raw = (stem or "").strip().lower()
    parts = raw.split("-")
    if len(parts) != 2:
        raise ValueError(_PAIR_ERROR.format(stem=stem))
    native, learning = parts
    if len(native) != 2 or len(learning) != 2:
        raise ValueError(_PAIR_ERROR.format(stem=stem))
    if not native.isalpha() or not learning.isalpha():
        raise ValueError(_PAIR_ERROR.format(stem=stem))
    return GrammarPair(native=native, learning=learning)


def list_catalog_pairs(session: Session) -> list[GrammarPair]:
    """Distinct native–learning pairs that already have catalog rows."""
    stmt = select(
        GrammarCatalog.native_language_code,
        GrammarCatalog.learning_language_code,
    ).distinct()
    out: set[GrammarPair] = set()
    for native, learning in session.exec(stmt).all():
        n = str(native or "").strip().lower()
        t = str(learning or "").strip().lower()
        if len(n) == 2 and len(t) == 2:
            out.add(GrammarPair(native=n, learning=t))
    return sorted(out, key=lambda p: (p.native, p.learning))


def filter_catalog_pairs(
    available: list[GrammarPair],
    *,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
) -> tuple[list[GrammarPair], list[str]]:
    """Intersect catalog pairs with optional CLI filters.

    Returns (selected, warning messages for requested pairs that are missing).
    """
    selected = list(available)
    warnings: list[str] = []
    if pairs is not None:
        wanted: list[GrammarPair] = []
        available_stems = {p.stem for p in available}
        for raw in pairs:
            pair = parse_grammar_pair_stem(raw)
            if pair.stem not in available_stems:
                warnings.append(f"pair {pair.stem!r} has no grammar_catalog rows; skipping")
                continue
            wanted.append(pair)
        wanted_stems = {p.stem for p in wanted}
        selected = [p for p in selected if p.stem in wanted_stems]
    if native:
        n = native.strip().lower()
        selected = [p for p in selected if p.native == n]
    if learning:
        t = learning.strip().lower()
        selected = [p for p in selected if p.learning == t]
    return selected, warnings
