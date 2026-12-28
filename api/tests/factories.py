"""Test data used across the suite: users and their headers, languages and scripts.

Import from tests as `from factories import make_user, ...` (tests/ is on sys.path via conftest).
Helpers that take a session commit in it; `make_user` without one opens its own.
"""
from __future__ import annotations

import uuid
from typing import Any, Optional, Sequence

from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import (
    Concept,
    ConceptTopic,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    Script,
    Topic,
    User,
    UserLemmaScript,
    UserTopic,
)


def bearer(user: User | int) -> dict:
    """Authorization headers for this user (or user id)."""
    user_id = user if isinstance(user, int) else user.id
    return {"Authorization": f"Bearer {create_access_token(data={'sub': str(user_id)})}"}


def make_user(session: Optional[Session] = None, *, prefix: str = "user", **fields: Any) -> User:
    """A user with a unique username and email; any User field can be given."""
    tag = uuid.uuid4().hex[:8]
    values: dict[str, Any] = {
        "username": f"{prefix}_{tag}", "email": f"{prefix}_{tag}@example.com", "lang_native": "en", "lang_learning": "",
    }
    user = User(**{**values, **fields})
    if session is None:
        with Session(engine) as own:
            return _save(own, user)
    return _save(session, user)


def _save(session: Session, user: User) -> User:
    session.add(user)
    session.commit()
    session.refresh(user)
    return user


def make_admin(session: Optional[Session] = None, **fields: Any) -> tuple[User, dict]:
    """An admin and its headers."""
    admin = make_user(session, prefix=fields.pop("prefix", "admin"), is_admin=True, **fields)
    return admin, bearer(admin)


def admin_headers(session: Optional[Session] = None, **fields: Any) -> dict:
    return make_admin(session, **fields)[1]


def ensure_lang(session: Session, code: str, name: Optional[str] = None) -> Language:
    """The language with this code, added when missing."""
    language = session.get(Language, code)
    if language is None:
        language = Language(code=code, name=name or code.upper())
        session.add(language)
        session.commit()
    return language


def ensure_script(
    session: Session,
    language_code: str = "en",
    *,
    script_id: Optional[int] = None,
    code: str = "latin",
    name: Optional[str] = None,
    type: str = "alphabet",
    is_default: bool = True,
    learning_order: int = 1,
    show_in_app: Optional[bool] = None,
    **link: Any,
) -> int:
    """The language, the script (by id when given, else by code) and the link between them;
    an existing link takes the given order and flags. Returns the script id."""
    ensure_lang(session, language_code)
    script = session.get(Script, script_id) if script_id is not None else session.exec(
        select(Script).where(Script.code == code)
    ).first()
    if script is None:
        script = Script(id=script_id, code=code, name=name or code.capitalize(), type=type)
    if show_in_app is not None:
        script.show_in_app = show_in_app
    session.add(script)
    session.commit()
    session.refresh(script)
    values = {"is_default": is_default, "learning_order": learning_order, **link}
    row = session.get(LanguageScript, (language_code, script.id))
    if row is None:
        row = LanguageScript(language_code=language_code, script_id=script.id, **values)
    else:
        for key, value in values.items():
            setattr(row, key, value)
    session.add(row)
    session.commit()
    return int(script.id)


def ensure_japanese_scripts(session: Session, *, romaji: bool = False) -> None:
    """Japanese ("jp") with kanji (default) and hiragana (pronunciation, hidden in the app); with
    `romaji`, a Latin transliteration first."""
    ensure_lang(session, "jp", "Japanese")
    if romaji:
        ensure_script(session, "jp", script_id=2, code="latin_translit", name="Latin (Transliteration)",
                      is_default=False, learning_order=1)
    start = 2 if romaji else 1
    ensure_script(session, "jp", script_id=12, code="kanji", type="logographic", learning_order=start)
    ensure_script(session, "jp", script_id=10, code="hiragana", type="syllabary", show_in_app=False,
                  is_default=False, learning_order=start + 1, is_pronunciation=True)


def learn_in(session: Session, user: User | int, language_code: str = "en", native: str = "en") -> int:
    """The user learns `language_code` (with Latin, script 1, as its default); returns the script id."""
    script_id = ensure_script(session, language_code, script_id=1)
    db_user = session.get(User, user if isinstance(user, int) else user.id)
    db_user.lang_learning = language_code
    db_user.lang_native = native
    session.add(db_user)
    session.commit()
    return script_id


def make_card(session: Session, *, user_id: int, term: str, language_code: str = "en", script_id: int = 1,
              **progress: Any) -> UserLemmaScript:
    """A concept with one lemma (its text in `script_id`) and the user's card on it (leitner_bin,
    graduated_at, next_review_at, …). Flushed, not committed."""
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.flush()
    lemma = Lemma(concept_id=concept.id, language_code=language_code, status="active", source="test")
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text=term))
    card = UserLemmaScript(user_id=user_id, lemma_id=lemma.id, script_id=script_id, **progress)
    session.add(card)
    session.flush()
    return card


def make_topic(session: Session, *, owner: User, name: str, word_type: str = "sentences",
               visibility: str = "private") -> Topic:
    """A deck and its owner's link to it."""
    topic = Topic(name=name, word_type=word_type, visibility=visibility)
    session.add(topic)
    session.flush()
    session.add(UserTopic(user_id=owner.id, topic_id=topic.id, owner=True))
    session.commit()
    session.refresh(topic)
    return topic


def make_concept(session: Session, *, user_id: Optional[int], term: str, kind: str = "sentences",
                 word_type: Optional[str] = None, topic_ids: Sequence[int] = ()) -> Concept:
    """A card without lemmas, in these decks; `word_type` is its part of speech."""
    concept = Concept(user_id=user_id, term=term, kind=kind, word_type=word_type)
    session.add(concept)
    session.flush()
    session.add_all(ConceptTopic(concept_id=concept.id, topic_id=topic_id) for topic_id in topic_ids)
    session.commit()
    session.refresh(concept)
    return concept
