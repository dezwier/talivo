"""The Cards tab's sidebar filters, as SQL."""

from __future__ import annotations

from collections import defaultdict
from collections.abc import Callable, Iterable
from contextlib import contextmanager
from contextvars import ContextVar
from dataclasses import dataclass, fields
from typing import Any

from sqlalchemy import and_, exists, func, or_, select
from sqlmodel import Session

from app.models.enums import TopicVisibility
from app.models.models import (
    Concept,
    ConceptImage,
    ConceptTopic,
    Language,
    Lemma,
    Topic,
    User,
    UserTopic,
)
from app.services.ai_model_service import current_model
from app.services.language_availability_service import get_enabled_language_codes

ENTRY_KINDS = ("word", "sentence")
MISSING = "missing"  # the model filters' value for what no model made yet

# Who has which language and topic is asked again for every pack a chart draws: inside
# ``remembered()`` each such lookup is made once.
_remembered: ContextVar[dict | None] = ContextVar("admin_cards_remembered", default=None)


@contextmanager
def remembered():
    token = _remembered.set({})
    try:
        yield
    finally:
        _remembered.reset(token)


def once(key: tuple, make: Callable[[], Any]) -> Any:
    """``make()``, kept under ``key`` while inside ``remembered()``."""
    kept = _remembered.get()
    if kept is None:
        return make()
    if key not in kept:
        kept[key] = make()
    return kept[key]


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
    # Only a language (lemmas) or language pair (cards) on topics a user of it follows: a concept
    # counts for a language when some user who speaks or learns it has (follows, or owns a private) one of the
    # concept's topics; for a pair, a user with that native and learning language.
    user_languages: bool = False
    # The lemma and card levels' model filter: "" = everything, a text model = only what it made,
    # MISSING = only what no model made yet. The generate buttons always make with the newest model.
    model: str = ""
    # The concept level's: "" = every concept, an image model = only the concepts it drew,
    # MISSING = only concepts without any image. Generating always uses the newest image model.
    image_model: str = ""
    prompt_status: str = ""
    # The admin's generate buttons: also make again the current model's work whose instructions
    # are not today's (outdated or untracked). The nightly jobs leave it off. A prompt filter
    # overrides it.
    stale_prompts: bool = False

    @classmethod
    def build(cls, **values: Any) -> CardsFilter:
        """From request values (lists or None); language codes lowercased."""
        def codes(raw: Any) -> tuple[str, ...]:
            return tuple(sorted({str(c).strip().lower() for c in raw or [] if str(c).strip()}))

        status = values.get("prompt_status") or ""
        if status not in ("", "current", "outdated", "untracked"):
            raise ValueError("Invalid prompt status")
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
            prompt_status=status,
            stale_prompts=bool(values.get("stale_prompts")) and not status,
            image_model=str(values.get("image_model") or "").strip(),
        )

    def as_dict(self) -> dict[str, Any]:
        return {f.name: list(v) if isinstance(v, tuple) else v for f in fields(self) for v in [getattr(self, f.name)]}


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


def image_clauses(f: CardsFilter) -> list:
    """The concept level's image model filter, on ``Concept`` (only that level uses it)."""
    if not f.image_model:
        return []
    has_image = exists().where(ConceptImage.concept_id == Concept.id)
    if f.image_model == MISSING:
        return [~has_image]
    return [exists().where(ConceptImage.concept_id == Concept.id, ConceptImage.model == f.image_model)]


def concept_ids_query(f: CardsFilter):
    return select(Concept.id).where(*concept_clauses(f))


def lemma_clauses(f: CardsFilter) -> list:
    """WHERE clauses on ``Lemma``: its concept matches, in the language and entry kind filters."""
    clauses: list = [Lemma.concept_id.in_(concept_ids_query(f))]
    if f.languages:
        clauses.append(Lemma.language_code.in_(f.languages))
    if f.entry_kinds:
        clauses.append(Lemma.entry_kind.in_(f.entry_kinds))
    if f.user_languages:
        clauses.append(lemma_has_users(f.topic_ids))
    return clauses


def _follows():
    """A user has a topic: follows it (new users follow A1.1), or owns it and it is private. A
    public pack is its author's only when they follow it, like anyone else."""
    public = select(Topic.id).where(Topic.visibility == TopicVisibility.PUBLIC)
    return or_(
        UserTopic.subscribed.is_(True),
        and_(UserTopic.owner.is_(True), UserTopic.topic_id.not_in(public)),
    )


def followed_topics():
    """The ids of the topics some user has (``_follows``), as a subquery."""
    return select(UserTopic.topic_id).where(_follows())


def topic_followers(session: Session, topic_ids: Iterable[int]) -> dict[int, int]:
    """Topic id -> users who have it (``_follows``; a words pack and a sentences pack alike)."""
    ids = sorted({int(t) for t in topic_ids})
    if not ids:
        return {}
    rows = session.exec(
        select(UserTopic.topic_id, func.count(func.distinct(UserTopic.user_id)))
        .where(UserTopic.topic_id.in_(ids), _follows()).group_by(UserTopic.topic_id)
    ).all()
    return {int(topic_id): int(n) for topic_id, n in rows}


def lemma_has_users(topic_ids: tuple[int, ...] = ()):
    """On ``Lemma``: some user who speaks or learns its language has one of its concept's topics;
    with ``topic_ids`` (the topic filter) one of those: a concept that is also on another topic
    does not count for the users of that other topic."""
    lang = func.lower(Lemma.language_code)
    return exists().where(
        *([ConceptTopic.topic_id.in_(topic_ids)] if topic_ids else []),
        ConceptTopic.concept_id == Lemma.concept_id, UserTopic.topic_id == ConceptTopic.topic_id, _follows(),
        User.id == UserTopic.user_id,
        or_(func.lower(func.trim(User.lang_native)) == lang, func.lower(func.trim(User.lang_learning)) == lang),
    ).correlate(Lemma)


@dataclass(frozen=True)
class TopicUsers:
    """Who has which topic: language -> topic -> users who speak or learn it, and (learning
    language, native language) -> topic -> users with that pair; and each concept's topics."""

    languages: dict[str, dict[int, int]]
    pairs: dict[tuple[str, str], dict[int, int]]
    concept_topics: dict[int, list[int]]

    def of_language(self, concept_id: int, language: str) -> int:
        """Users of the language on the concept's topics (its most followed one)."""
        topics = self.languages.get(language, {})
        return max((topics.get(t, 0) for t in self.concept_topics.get(concept_id, ())), default=0)

    def of_pair(self, concept_id: int, learning: str, native: str) -> int:
        topics = self.pairs.get((learning, native), {})
        return max((topics.get(t, 0) for t in self.concept_topics.get(concept_id, ())), default=0)


def topic_users(session: Session, topic_ids: tuple[int, ...] = ()) -> TopicUsers:
    """With ``topic_ids`` (the topic filter) a concept's topics are only those of them."""
    return once(("topic_users", tuple(topic_ids)), lambda: _topic_users(session, tuple(topic_ids)))


def _topic_users(session: Session, topic_ids: tuple[int, ...]) -> TopicUsers:
    native = func.lower(func.trim(func.coalesce(User.lang_native, "")))
    learning = func.lower(func.trim(func.coalesce(User.lang_learning, "")))
    languages: dict[str, dict[int, int]] = defaultdict(lambda: defaultdict(int))
    pairs: dict[tuple[str, str], dict[int, int]] = defaultdict(lambda: defaultdict(int))
    for n, lang, topic_id, count in session.exec(
        select(native, learning, UserTopic.topic_id, func.count(User.id))
        .join(UserTopic, UserTopic.user_id == User.id).where(_follows())
        .group_by(native, learning, UserTopic.topic_id)
    ).all():
        pairs[(str(lang), str(n))][int(topic_id)] += int(count)
        for code in {str(n), str(lang)} - {""}:
            languages[code][int(topic_id)] += int(count)
    concept_topics: dict[int, list[int]] = defaultdict(list)
    on_topics = select(ConceptTopic.concept_id, ConceptTopic.topic_id)
    if topic_ids:
        on_topics = on_topics.where(ConceptTopic.topic_id.in_(topic_ids))
    for concept_id, topic_id in session.exec(on_topics).all():
        concept_topics[int(concept_id)].append(int(topic_id))
    return TopicUsers(languages, pairs, concept_topics)


def text_model(f: CardsFilter) -> str:
    """The model the generate buttons make with, which the lemma and card states count against."""
    return current_model("text")


def made_by(f: CardsFilter) -> str | None:
    """The model filter: None (everything), a text model (only what it made) or MISSING (only what
    no model made yet)."""
    return f.model or None


def users_by_pair(session: Session, topic_ids: tuple[int, ...] | None = None) -> dict[tuple[str, str], int]:
    """(native, learning) -> how many users have that pair; a blank language is ''. With
    ``topic_ids`` (the charts' rows): only users who have a topic (``_follows``), one of
    those when any are given."""
    return once(("users_by_pair", topic_ids), lambda: _users_by_pair(session, topic_ids))


def _users_by_pair(session: Session, topic_ids: tuple[int, ...] | None) -> dict[tuple[str, str], int]:
    native = func.lower(func.trim(func.coalesce(User.lang_native, "")))
    learning = func.lower(func.trim(func.coalesce(User.lang_learning, "")))
    stmt = select(native, learning, func.count(User.id)).group_by(native, learning)
    if topic_ids is not None:
        has = exists().where(UserTopic.user_id == User.id, _follows())
        stmt = stmt.where(has.where(UserTopic.topic_id.in_(topic_ids)) if topic_ids else has)
    return {(str(n), str(lang)): int(count) for n, lang, count in session.exec(stmt).all()}


def users_by_language(session: Session, topic_ids: tuple[int, ...] | None = None) -> dict[str, dict[str, int]]:
    """Language -> {"native": users who speak it, "learning": users who learn it}; with
    ``topic_ids`` only users who have a topic, as ``users_by_pair``."""
    out: dict[str, dict[str, int]] = {}
    for (native, learning), count in users_by_pair(session, topic_ids).items():
        for code, role in ((native, "native"), (learning, "learning")):
            if code:
                counts = out.setdefault(code, {"native": 0, "learning": 0})
                counts[role] += count
    return out


def user_language_codes(session: Session) -> set[str]:
    """Every language some user has as native or learning language."""
    return set(users_by_language(session))


def _in_play(session: Session, f: CardsFilter, picked: tuple[str, ...]) -> list[str]:
    codes = list(picked) or sorted(once(("enabled",), lambda: get_enabled_language_codes(session)))
    if f.user_languages:
        users = user_language_codes(session)
        codes = [c for c in codes if c in users]
    return codes


def lemma_languages(session: Session, f: CardsFilter) -> list[str]:
    """The lemma languages in play: the filter's, else every enabled language; with
    ``user_languages`` only those some user speaks or learns."""
    return _in_play(session, f, f.languages)


def native_languages(session: Session, f: CardsFilter) -> list[str]:
    """The explanation languages in play, picked the same way as the lemma languages; unpicked,
    only living ones (an ancient or fictional language is nobody's native language)."""
    codes = _in_play(session, f, f.natives)
    if f.natives:
        return codes
    living = once(("living",), lambda: set(
        session.exec(select(Language.code).where(Language.category == "living")).scalars()
    ))
    return [c for c in codes if c in living]


def language_names(session: Session) -> dict[str, str]:
    return {code: name for code, name in session.exec(select(Language.code, Language.name)).all()}


def language_speakers(session: Session) -> dict[str, int]:
    """Language -> its rough count of speakers (0 when unknown)."""
    return {code: int(n or 0) for code, n in session.exec(select(Language.code, Language.speakers)).all()}


def learner_concept_clause():
    """A concept a learner (not an admin) made: its image may be their own photo."""
    return Concept.user_id.in_(select(User.id).where(User.is_admin.is_(False)))
