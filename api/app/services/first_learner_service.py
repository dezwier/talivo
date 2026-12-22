"""Whether a user is the first with their languages: nobody else has them yet,
or the language has no lemmas yet.

The nightly jobs make lemmas and breakdowns for the languages and pairs some user has
(app/crons/crons.yaml), so the first user of a language, or of a pair, sees cards
without translations or breakdowns until then. The app tells them so.
"""
from __future__ import annotations

from sqlalchemy import func, or_
from sqlmodel import Session, select

from app.models.lemma import Lemma
from app.models.user import User


def _others(session: Session, user_id: int, *conditions) -> int:
    query = select(func.count()).select_from(User).where(User.id != user_id, *conditions)
    return int(session.exec(query).one())


def _has_lemmas(session: Session, code: str) -> bool:
    query = select(Lemma.id).where(func.lower(Lemma.language_code) == code).limit(1)
    return session.exec(query).first() is not None


def first_learner(session: Session, user: User) -> tuple[list[str], bool]:
    """The user's languages (native, learning) no other user has as either or that
    have no lemmas yet (someone else had it, the night has not come), and whether
    no other user has the same pair."""
    native = (user.lang_native or "").strip().lower()
    learning = (user.lang_learning or "").strip().lower()
    languages: list[str] = []
    for code in dict.fromkeys(c for c in (native, learning) if c):
        in_use = or_(func.lower(User.lang_native) == code, func.lower(User.lang_learning) == code)
        if _others(session, user.id, in_use) == 0 or not _has_lemmas(session, code):
            languages.append(code)
    pair = bool(native and learning and native != learning) and _others(
        session,
        user.id,
        func.lower(User.lang_native) == native,
        func.lower(User.lang_learning) == learning,
    ) == 0
    return languages, pair
