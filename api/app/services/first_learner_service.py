"""Whether a user is the first with their languages: nobody else has them yet,
or the language has no lemmas yet. Once its starter packs are there, it no longer counts.

The nightly jobs make lemmas and breakdowns for the languages and pairs some user has
(app/crons/crons.yaml), so the first user of a language, or of a pair, sees cards
without translations or breakdowns until then. The app tells them so.
"""
from __future__ import annotations

from sqlalchemy import distinct, func, or_
from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.lemma import Lemma
from app.models.user import User
from app.services.topic_service.default_subscriptions import resolve_default_starter_topic_ids

# A starter pack counts as made with this share of its lemmas: a few can fail in a run.
STARTER_MADE_SHARE = 0.9


def _others(session: Session, user_id: int, *conditions) -> int:
    query = select(func.count()).select_from(User).where(User.id != user_id, *conditions)
    return int(session.exec(query).one())


def _has_lemmas(session: Session, code: str) -> bool:
    query = select(Lemma.id).where(func.lower(Lemma.language_code) == code).limit(1)
    return session.exec(query).first() is not None


def _starter_packs_made(session: Session, code: str) -> bool:
    """The packs every new user follows (A1.1 Vocab) have their lemmas in this language."""
    topic_ids = resolve_default_starter_topic_ids(session)
    if not topic_ids:
        return False
    in_packs = ConceptTopic.topic_id.in_(topic_ids)
    total = session.exec(select(func.count(distinct(ConceptTopic.concept_id))).where(in_packs)).one()
    made = session.exec(
        select(func.count(distinct(Lemma.concept_id)))
        .join(ConceptTopic, ConceptTopic.concept_id == Lemma.concept_id)
        .where(in_packs, func.lower(Lemma.language_code) == code)
    ).one()
    return total > 0 and made >= total * STARTER_MADE_SHARE


def first_learner(session: Session, user: User) -> tuple[list[str], bool]:
    """The user's languages (native, learning) no other user has as either or that
    have no lemmas yet (someone else had it, the night has not come), without those
    whose starter packs are made; and whether no other user has the same pair."""
    native = (user.lang_native or "").strip().lower()
    learning = (user.lang_learning or "").strip().lower()
    languages: list[str] = []
    for code in dict.fromkeys(c for c in (native, learning) if c):
        in_use = or_(func.lower(User.lang_native) == code, func.lower(User.lang_learning) == code)
        first = _others(session, user.id, in_use) == 0 or not _has_lemmas(session, code)
        if first and not _starter_packs_made(session, code):
            languages.append(code)
    pair = bool(native and learning and native != learning) and _others(
        session,
        user.id,
        func.lower(User.lang_native) == native,
        func.lower(User.lang_learning) == learning,
    ) == 0
    return languages, pair
