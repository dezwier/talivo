"""Native–learning pairs of the course: their stems, the users on them and their names."""
from __future__ import annotations

from collections.abc import Mapping, Sequence
from dataclasses import dataclass

from sqlalchemy import func, select
from sqlmodel import Session

from app.models.language import Language
from app.models.user import User

_PAIR_ERROR = (
    "course pair must be '{{native}}-{{learning}}' "
    "(two 2-letter codes, e.g. en-it); got {stem!r}"
)

DEFAULT_MAX_PER_RUN = 50


@dataclass(frozen=True)
class CoursePair:
    """One native–learning language combination."""

    native: str
    learning: str

    @property
    def stem(self) -> str:
        return f"{self.native}-{self.learning}"


def format_pair_stem(native: str, learning: str) -> str:
    return f"{native.strip().lower()}-{learning.strip().lower()}"


def parse_pair_stem(stem: str) -> CoursePair:
    """Parse `{native}-{learning}` (a CLI or admin pair)."""
    raw = (stem or "").strip().lower()
    parts = raw.split("-")
    if len(parts) != 2:
        raise ValueError(_PAIR_ERROR.format(stem=stem))
    native, learning = parts
    if len(native) != 2 or len(learning) != 2:
        raise ValueError(_PAIR_ERROR.format(stem=stem))
    if not native.isalpha() or not learning.isalpha():
        raise ValueError(_PAIR_ERROR.format(stem=stem))
    return CoursePair(native=native, learning=learning)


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


def language_name(session: Session, code: str) -> str:
    """The language's name, as the prompts use it; a code not in the languages table raises."""
    language = session.get(Language, code)
    if language is None or not language.name:
        raise ValueError(f"language code {code!r} is not in the languages table")
    return str(language.name)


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
        out[format_pair_stem(n, t)] = int(count or 0)
    return out


def list_user_language_pairs(session: Session) -> list[CoursePair]:
    """User native–learning pairs whose codes exist in the languages table."""
    pairs: list[CoursePair] = []
    for stem in user_counts_by_pair(session):
        pair = parse_pair_stem(stem)
        if session.get(Language, pair.native) is None:
            continue
        if session.get(Language, pair.learning) is None:
            continue
        pairs.append(pair)
    return pairs


def pair_speakers(session: Session, pairs: Sequence[CoursePair]) -> dict[str, tuple[int, int]]:
    """Per pair stem, the speakers of its learning language, then of its native language (unknown
    counts as 0): pairs rank on the language learnt first."""
    codes = {c for p in pairs for c in (p.native, p.learning)}
    if not codes:
        return {}
    speakers = {
        code: int(n or 0)
        for code, n in session.exec(
            select(Language.code, Language.speakers).where(Language.code.in_(codes))  # type: ignore[attr-defined]
        ).all()
    }
    return {p.stem: (speakers.get(p.learning, 0), speakers.get(p.native, 0)) for p in pairs}


def order_pairs_by_busyness(
    pairs: Sequence[CoursePair],
    *,
    user_counts: Mapping[str, int],
    speakers: Mapping[str, tuple[int, int]] | None = None,
) -> list[CoursePair]:
    """Most users first; equal users by the speakers of the learning language, then of the native
    language, most first; then by stem."""
    spoken = speakers or {}

    def key(p: CoursePair) -> tuple:
        learning, native = spoken.get(p.stem, (0, 0))
        return (-int(user_counts.get(p.stem, 0)), -int(learning), -int(native), p.stem)

    return sorted(pairs, key=key)


def rank_pairs_by_busyness(session: Session, pairs: Sequence[CoursePair]) -> list[CoursePair]:
    """Order pairs by their users (busiest first), then by the speakers of the learning language,
    then of the native language, then by stem."""
    if not pairs:
        return []
    return order_pairs_by_busyness(
        pairs, user_counts=user_counts_by_pair(session), speakers=pair_speakers(session, pairs)
    )
