"""Native–learning pair identity for grammar catalogs."""
from __future__ import annotations

from collections import Counter, defaultdict
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from typing import Any

from sqlalchemy import func, or_, select
from sqlmodel import Session

from app.models.grammar_catalog import GrammarCatalog
from app.models.language import Language
from app.models.user import User
from app.models.user_grammar import UserGrammar

_CEFR_LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
_CEFR_ORDER = {level: i for i, level in enumerate(_CEFR_LEVELS)}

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
    """Finished article lessons per native–learning pair (user×article with is_read)."""
    stmt = (
        select(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            func.count(UserGrammar.id),
        )
        .select_from(UserGrammar)
        .join(GrammarCatalog, GrammarCatalog.id == UserGrammar.grammar_catalog_id)
        .where(UserGrammar.is_read.is_(True))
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


ComboKey = tuple[str, str]


@dataclass(frozen=True)
class ComboBusyness:
    """Demand for one native–learning pair at one CEFR band.

    ``users`` counts learners currently at this band or any later catalog band
    on the pair (an A2 learner also counts toward A1). ``reads`` is finished
    article lessons at this band only.
    """

    users: int
    reads: int

    @property
    def has_demand(self) -> bool:
        return self.users > 0 or self.reads > 0


def normalize_combo_cefr(raw: str | None) -> str:
    value = str(raw or "").strip().upper()
    return value or "?"


def feature_combo_key(feat: Mapping[str, Any]) -> ComboKey:
    native = str(feat.get("native_language_code") or "").strip().lower()
    learning = str(feat.get("learning_language_code") or "").strip().lower()
    return (format_grammar_pair_stem(native, learning), normalize_combo_cefr(feat.get("cefr")))


def _combo_cefr_walk(stem: str, catalog_counts: Mapping[ComboKey, int]) -> list[str]:
    present = {cefr for key_stem, cefr in catalog_counts if key_stem == stem}
    ordered = [level for level in _CEFR_LEVELS if level in present]
    extra = sorted(cefr for cefr in present if cefr not in _CEFR_ORDER)
    return ordered + extra


def _eligible_users_for_stems(
    session: Session, stems: set[str]
) -> list[tuple[int, str]]:
    """(user_id, pair stem) for users whose native–learning pair is in stems."""
    if not stems:
        return []
    pair_filters = []
    for stem in stems:
        try:
            pair = parse_grammar_pair_stem(stem)
        except ValueError:
            continue
        pair_filters.append(
            (func.lower(func.trim(User.lang_native)) == pair.native)
            & (func.lower(func.trim(User.lang_learning)) == pair.learning)
        )
    if not pair_filters:
        return []
    native = func.lower(func.trim(User.lang_native))
    learning = func.lower(func.trim(User.lang_learning))
    stmt = (
        select(User.id, native, learning)
        .where(User.lang_native.isnot(None))
        .where(User.lang_learning.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.trim(User.lang_learning) != "")
        .where(native != learning)
        .where(or_(*pair_filters))
    )
    out: list[tuple[int, str]] = []
    for user_id, n_raw, t_raw in session.exec(stmt).all():
        n = str(n_raw or "").strip().lower()
        t = str(t_raw or "").strip().lower()
        if len(n) != 2 or len(t) != 2:
            continue
        out.append((int(user_id), format_grammar_pair_stem(n, t)))
    return out


def combo_busyness_for_features(
    session: Session, features: Sequence[Mapping[str, Any]]
) -> dict[ComboKey, ComboBusyness]:
    """Users at each pair+CEFR (inclusive of earlier bands), plus finished reads.

    A user's current band is the first incomplete CEFR on the pair (all catalog
    rows at earlier bands are `is_read`). They then count for that band and every
    earlier catalog band on the pair — so an A2 learner also counts toward A1.
    Users with no reads sit at the first band that has catalog rows, usually A1.
    """
    if not features:
        return {}

    catalog_counts: Counter[ComboKey] = Counter()
    catalog_ids: list[int] = []
    stems: set[str] = set()
    for feat in features:
        key = feature_combo_key(feat)
        catalog_counts[key] += 1
        catalog_ids.append(int(feat["id"]))
        stems.add(key[0])

    read_counts: Counter[ComboKey] = Counter()
    user_reads: dict[tuple[int, str], Counter[str]] = defaultdict(Counter)
    read_stmt = (
        select(
            UserGrammar.user_id,
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            GrammarCatalog.cefr,
            func.count(UserGrammar.id),
        )
        .select_from(UserGrammar)
        .join(GrammarCatalog, GrammarCatalog.id == UserGrammar.grammar_catalog_id)
        .where(UserGrammar.is_read.is_(True))
        .where(UserGrammar.grammar_catalog_id.in_(catalog_ids))
        .group_by(
            UserGrammar.user_id,
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            GrammarCatalog.cefr,
        )
    )
    for user_id, n_raw, t_raw, cefr_raw, count in session.exec(read_stmt).all():
        n = str(n_raw or "").strip().lower()
        t = str(t_raw or "").strip().lower()
        if len(n) != 2 or len(t) != 2:
            continue
        stem = format_grammar_pair_stem(n, t)
        cefr = normalize_combo_cefr(cefr_raw)
        n_reads = int(count or 0)
        read_counts[(stem, cefr)] += n_reads
        user_reads[(int(user_id), stem)][cefr] += n_reads

    user_counts: Counter[ComboKey] = Counter()
    for user_id, stem in _eligible_users_for_stems(session, stems):
        reads_by_cefr = user_reads.get((user_id, stem), Counter())
        reached: list[str] = []
        for cefr in _combo_cefr_walk(stem, catalog_counts):
            reached.append(cefr)
            if int(reads_by_cefr.get(cefr, 0)) < int(catalog_counts[(stem, cefr)]):
                break
        for cefr in reached:
            user_counts[(stem, cefr)] += 1

    keys = set(catalog_counts) | set(read_counts) | set(user_counts)
    return {
        key: ComboBusyness(
            users=int(user_counts.get(key, 0)),
            reads=int(read_counts.get(key, 0)),
        )
        for key in keys
    }


def combo_busyness_sort_key(
    stem: str, cefr: str, users: int, reads: int
) -> tuple[int, int, int, str]:
    """Cron + Guides table order: users, reads, earlier CEFR, then pair stem."""
    level = normalize_combo_cefr(cefr)
    return (
        -int(users),
        -int(reads),
        _CEFR_ORDER.get(level, 99),
        stem,
    )


def order_features_by_combo_busyness(
    features: Sequence[Mapping[str, Any]],
    busyness: Mapping[ComboKey, ComboBusyness],
) -> list[dict[str, Any]]:
    """Most users first, then most reads, then earlier CEFR, then pair, then step."""
    input_order = {id(feat): i for i, feat in enumerate(features)}

    def sort_key(feat: Mapping[str, Any]) -> tuple:
        key = feature_combo_key(feat)
        stats = busyness.get(key) or ComboBusyness(0, 0)
        step = feat.get("step")
        has_step = 0 if step is None else 1
        return (
            *combo_busyness_sort_key(key[0], key[1], stats.users, stats.reads),
            -has_step,
            int(step or 0),
            str(feat.get("name") or ""),
            input_order[id(feat)],
        )

    return sorted(features, key=sort_key)


def rank_guide_queue(
    session: Session, features: Sequence[Mapping[str, Any]]
) -> tuple[list[dict[str, Any]], dict[ComboKey, ComboBusyness], int]:
    """Drop pair+CEFR combos with 0 users and 0 reads; rank the rest by demand."""
    if not features:
        return [], {}, 0
    busyness = combo_busyness_for_features(session, features)
    kept = [
        dict(feat)
        for feat in features
        if (busyness.get(feature_combo_key(feat)) or ComboBusyness(0, 0)).has_demand
    ]
    skipped = len(features) - len(kept)
    return order_features_by_combo_busyness(kept, busyness), busyness, skipped


def _count_word(n: int, singular: str) -> str:
    return f"{n} {singular}" if n == 1 else f"{n} {singular}s"


def guide_queue_combo_lines(
    features: Sequence[Mapping[str, Any]],
    busyness: Mapping[ComboKey, ComboBusyness] | None = None,
) -> list[str]:
    """One line per pair+CEFR combo, in the given (generation) order."""
    combo_n: Counter[ComboKey] = Counter()
    order: list[ComboKey] = []
    seen: set[ComboKey] = set()
    for feat in features:
        key = feature_combo_key(feat)
        combo_n[key] += 1
        if key not in seen:
            seen.add(key)
            order.append(key)
    lines: list[str] = []
    for key in order:
        stem, cefr = key
        n = combo_n[key]
        if busyness is None:
            lines.append(f"{stem} {cefr} ({n})")
            continue
        stats = busyness.get(key) or ComboBusyness(0, 0)
        lines.append(
            f"{stem} {cefr}: {_count_word(stats.users, 'user')}, "
            f"{_count_word(stats.reads, 'read')} ({n})"
        )
    return lines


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
