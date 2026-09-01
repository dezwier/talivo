"""Native–learning pair identity for grammar catalogs."""
from __future__ import annotations

from collections.abc import Mapping, Sequence
from dataclasses import dataclass

from sqlalchemy import func, select
from sqlmodel import Session

from app.models.grammar_catalog import GrammarCatalog
from app.models.language import Language
from app.models.user import User
from app.models.user_grammar import UserGrammar
from app.services.user_grammar_service import GRAMMAR_ARTICLE_READ_SECONDS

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


def user_counts_by_pair(session: Session) -> dict[str, int]:
    """Distinct users per native–learning pair (learning != native, both codes set)."""
    native = func.lower(func.trim(User.lang_native))
    learning = func.lower(func.trim(User.lang_learning))
    stmt = (
        select(native, learning, func.count(func.distinct(User.id)))
        .where(User.lang_native.isnot(None))
        .where(User.lang_learning.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.trim(User.lang_learning) != "")
        .where(native != learning)
        .group_by(native, learning)
    )
    out: dict[str, int] = {}
    for n_raw, t_raw, count in session.exec(stmt).all():
        n = str(n_raw or "").strip().lower()
        t = str(t_raw or "").strip().lower()
        if len(n) != 2 or len(t) != 2 or not n.isalpha() or not t.isalpha():
            continue
        out[format_grammar_pair_stem(n, t)] = int(count or 0)
    return out


def article_read_counts_by_pair(session: Session) -> dict[str, int]:
    """Completed article reads per native–learning pair (user×article at the read threshold)."""
    stmt = (
        select(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            func.count(UserGrammar.id),
        )
        .select_from(UserGrammar)
        .join(GrammarCatalog, GrammarCatalog.id == UserGrammar.grammar_catalog_id)
        .where(UserGrammar.total_read_seconds >= GRAMMAR_ARTICLE_READ_SECONDS)
        .group_by(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
        )
    )
    out: dict[str, int] = {}
    for n_raw, t_raw, count in session.exec(stmt).all():
        n = str(n_raw or "").strip().lower()
        t = str(t_raw or "").strip().lower()
        if len(n) != 2 or len(t) != 2 or not n.isalpha() or not t.isalpha():
            continue
        out[format_grammar_pair_stem(n, t)] = int(count or 0)
    return out


def list_user_language_pairs(session: Session) -> list[GrammarPair]:
    """User native–learning pairs whose codes exist in the languages table."""
    pairs: list[GrammarPair] = []
    for stem in user_counts_by_pair(session):
        pair = parse_grammar_pair_stem(stem)
        if session.get(Language, pair.native) is None:
            continue
        if session.get(Language, pair.learning) is None:
            continue
        pairs.append(pair)
    return pairs


def order_pairs_by_busyness(
    pairs: Sequence[GrammarPair],
    *,
    user_counts: Mapping[str, int],
    read_counts: Mapping[str, int] | None = None,
) -> list[GrammarPair]:
    """Most users first; equal users break ties by article reads (desc), then input order."""
    reads = read_counts or {}
    input_order = {p.stem: i for i, p in enumerate(pairs)}
    return sorted(
        pairs,
        key=lambda p: (
            -int(user_counts.get(p.stem, 0)),
            -int(reads.get(p.stem, 0)),
            input_order[p.stem],
        ),
    )


def rank_pairs_by_busyness(session: Session, pairs: Sequence[GrammarPair]) -> list[GrammarPair]:
    """Order pairs by users, then completed article reads (busiest first)."""
    if not pairs:
        return []
    return order_pairs_by_busyness(
        pairs,
        user_counts=user_counts_by_pair(session),
        read_counts=article_read_counts_by_pair(session),
    )


DEFAULT_MAX_PER_RUN = 50


def normalize_max_per_run(
    value: int | None, *, default: int = DEFAULT_MAX_PER_RUN
) -> int | None:
    """None → `default`; 0 or negative → unlimited."""
    if value is None:
        return default
    n = int(value)
    if n <= 0:
        return None
    return n
