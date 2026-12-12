"""The Cards tab's sidebar filters, as SQL."""

from __future__ import annotations

from dataclasses import dataclass, fields
from typing import Any, Literal

from sqlalchemy import func, select
from sqlmodel import Session

from app.models.models import Concept, ConceptTopic, Language, Lemma, Topic, User
from app.services.ai_model_service import current_model
from app.services.language_availability_service import get_enabled_language_codes

ENTRY_KINDS = ("word", "phrase", "sentence")


@dataclass(frozen=True)
class CardsFilter:
    """Concept filters (every level), then the lemma language and the card's explanation
    language. An empty tuple means "any"."""

    topic_ids: tuple[int, ...] = ()
    cefr: tuple[str, ...] = ()
    word_types: tuple[str, ...] = ()
    term: str = ""
    languages: tuple[str, ...] = ()
    natives: tuple[str, ...] = ()
    entry_kinds: tuple[str, ...] = ()
    # Only languages some user has as native or learning language.
    user_languages: bool = False
    # What the lemma and card levels look at and their buttons (re)make, always with the newest
    # model: a text model's work (empty = the newest's), or MISSING (what nothing made yet).
    model: str = ""

    @classmethod
    def build(cls, **values: Any) -> CardsFilter:
        """From request values (lists or None); language codes lowercased."""
        def codes(raw: Any) -> tuple[str, ...]:
            return tuple(sorted({str(c).strip().lower() for c in raw or [] if str(c).strip()}))

        kinds = codes(values.get("entry_kinds"))
        unknown = [k for k in kinds if k not in ENTRY_KINDS]
        if unknown:
            raise ValueError(f"invalid entry_kind: {', '.join(unknown)}")
        return cls(
            topic_ids=tuple(sorted({int(t) for t in values.get("topic_ids") or []})),
            cefr=tuple(sorted({str(c).strip() for c in values.get("cefr") or [] if str(c).strip()})),
            word_types=tuple(sorted({str(w).strip() for w in values.get("word_types") or [] if str(w).strip()})),
            term=str(values.get("term") or "").strip(),
            languages=codes(values.get("languages")),
            natives=codes(values.get("natives")),
            entry_kinds=kinds,
            user_languages=bool(values.get("user_languages")),
            model=str(values.get("model") or "").strip(),
        )

    def as_dict(self) -> dict[str, Any]:
        return {f.name: list(v) if isinstance(v, tuple) else v for f in fields(self) for v in [getattr(self, f.name)]}

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> CardsFilter:
        return cls.build(**{f.name: data.get(f.name) for f in fields(cls)})


def concept_clauses(f: CardsFilter) -> list:
    """WHERE clauses on ``Concept``."""
    clauses: list = []
    if f.topic_ids:
        # Not correlated: queries that join ConceptTopic themselves stay valid.
        clauses.append(Concept.id.in_(
            select(ConceptTopic.concept_id).where(ConceptTopic.topic_id.in_(f.topic_ids))
        ))
    if f.cefr:
        clauses.append(Concept.cefr.in_(f.cefr))
    if f.word_types:
        clauses.append(Concept.word_type.in_(f.word_types))
    if f.term:
        clauses.append(Concept.term.ilike(f"%{f.term}%"))
    return clauses


def concept_ids_query(f: CardsFilter):
    return select(Concept.id).where(*concept_clauses(f))


def lemma_clauses(f: CardsFilter) -> list:
    """WHERE clauses on ``Lemma``: its concept matches, in the language and entry kind filters."""
    clauses: list = [Lemma.concept_id.in_(concept_ids_query(f))]
    if f.languages:
        clauses.append(Lemma.language_code.in_(f.languages))
    if f.entry_kinds:
        clauses.append(Lemma.entry_kind.in_(f.entry_kinds))
    return clauses


MISSING = "missing"
Scope = Literal["newest", "model", "missing"]


def text_model(f: CardsFilter) -> str:
    """The text model the lemma and card levels count as made (the newest for MISSING)."""
    return f.model if f.model and f.model != MISSING else current_model("text")


def model_scope(f: CardsFilter) -> Scope:
    """What the generate buttons make, always with the newest model:

    - ``newest``: what it hasn't made yet (missing, or another model's only); rerun: also its own;
    - ``model``: what an older model made and the newest hasn't redone; rerun: also what it has;
    - ``missing``: only what no model made yet.
    """
    if f.model == MISSING:
        return "missing"
    return "newest" if text_model(f) == current_model("text") else "model"


def users_by_pair(session: Session) -> dict[tuple[str, str], int]:
    """(native, learning) -> how many users have that pair; a blank language is ''."""
    native = func.lower(func.trim(func.coalesce(User.lang_native, "")))
    learning = func.lower(func.trim(func.coalesce(User.lang_learning, "")))
    rows = session.exec(select(native, learning, func.count(User.id)).group_by(native, learning)).all()
    return {(str(n), str(lang)): int(count) for n, lang, count in rows}


def users_by_language(session: Session) -> dict[str, dict[str, int]]:
    """Language -> {"native": users who speak it, "learning": users who learn it}."""
    out: dict[str, dict[str, int]] = {}
    for (native, learning), count in users_by_pair(session).items():
        for code, role in ((native, "native"), (learning, "learning")):
            if code:
                counts = out.setdefault(code, {"native": 0, "learning": 0})
                counts[role] += count
    return out


def user_language_codes(session: Session) -> set[str]:
    """Every language some user has as native or learning language."""
    return set(users_by_language(session))


def _in_play(session: Session, f: CardsFilter, picked: tuple[str, ...]) -> list[str]:
    codes = list(picked) or sorted(get_enabled_language_codes(session))
    if f.user_languages:
        users = user_language_codes(session)
        codes = [c for c in codes if c in users]
    return codes


def lemma_languages(session: Session, f: CardsFilter) -> list[str]:
    """The lemma languages in play: the filter's, else every enabled language; with
    ``user_languages`` only those some user speaks or learns."""
    return _in_play(session, f, f.languages)


def native_languages(session: Session, f: CardsFilter) -> list[str]:
    """The explanation languages in play, picked the same way as the lemma languages."""
    return _in_play(session, f, f.natives)


def language_names(session: Session) -> dict[str, str]:
    return {code: name for code, name in session.exec(select(Language.code, Language.name)).all()}


def learner_concept_clause():
    """A concept a learner (not an admin) made: its image may be their own photo."""
    return Concept.user_id.in_(select(User.id).where(User.is_admin.is_(False)))


def topic_level_by_concept(session: Session, concept_ids: list[int]) -> dict[int, str]:
    """Concept id -> its lowest public topic name (A1.1 Vocab before A1.2 Vocab), for ordering."""
    out: dict[int, str] = {}
    for start in range(0, len(concept_ids), 5000):
        chunk = concept_ids[start:start + 5000]
        rows = session.exec(
            select(ConceptTopic.concept_id, func.min(func.lower(func.trim(Topic.name))))
            .join(Topic, Topic.id == ConceptTopic.topic_id)
            .where(ConceptTopic.concept_id.in_(chunk))
            .group_by(ConceptTopic.concept_id)
        ).all()
        out.update({int(cid): name or "" for cid, name in rows})
    return out
