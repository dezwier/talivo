"""What Premium unlocks to learn: vocab packs and Course levels. A free user follows and learns only the free packs (admin setting
``free_vocab_packs``, default ``A1.1``); every other pack is a preview: its cards show in the
dictionary, but it cannot be followed, lessons draw no new cards from it and it does not
export. Cards a user already learns stay in their reviews. Premium (and admins) have all.

The Course works alike: a free user starts new theory cards of the free levels only (admin setting
``free_theory_levels``, default ``A1``); a card already in their deck stays theirs.
"""

from __future__ import annotations

from typing import NamedTuple, Optional

from sqlalchemy import or_
from sqlmodel import Session, col, func, select

from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import Lemma, User, UserLemmaScript, UserTopic
from app.models.topic import Topic
from app.services.concept_service.cefr_topics import pack_number, parse_cefr_vocab_topic_name
from app.services.concept_service.pack_order import pack_rank
from app.services.pack_view import pack_links
from app.services.platform_config.registry import PlatformConfigKey
from app.services.platform_config.service import get_str
from app.services.subscription_service import is_user_subscriber

PREMIUM_REQUIRED = "premium_required"


def pack_code(topic_name: Optional[str]) -> Optional[str]:
    """``A1.3 Vocab`` -> ``A1.3``; None when the name is not a pack."""
    number = pack_number(topic_name)
    band = parse_cefr_vocab_topic_name(topic_name)
    if number is None or band is None:
        return None
    return f"{band}.{number}"


def _codes(key: PlatformConfigKey) -> frozenset[str]:
    return frozenset(code.strip().upper() for code in get_str(key).split(",") if code.strip())


def free_pack_codes() -> frozenset[str]:
    return _codes(PlatformConfigKey.FREE_VOCAB_PACKS)


def free_theory_levels() -> frozenset[str]:
    return _codes(PlatformConfigKey.FREE_THEORY_LEVELS)


def is_premium_pack(topic: Topic) -> bool:
    """A public pack outside the free packs."""
    if topic.visibility != TopicVisibility.PUBLIC:
        return False
    code = pack_code(topic.name)
    return code is not None and code not in free_pack_codes()


def has_all_packs(session: Session, user: Optional[User]) -> bool:
    if user is None or user.id is None:
        return False
    return bool(getattr(user, "is_admin", False)) or is_user_subscriber(session, user.id)


def is_locked_for(session: Session, topic: Topic, user: Optional[User]) -> bool:
    return is_premium_pack(topic) and not has_all_packs(session, user)


def open_theory_levels(session: Session, user: Optional[User]) -> Optional[frozenset[str]]:
    """The Course levels the user may start cards of; None when every level is open."""
    return None if has_all_packs(session, user) else free_theory_levels()


def public_packs(session: Session) -> list[Topic]:
    rows = session.exec(
        select(Topic).where(
            Topic.visibility == TopicVisibility.PUBLIC,
            Topic.word_type == TopicWordType.WORDS,
            col(Topic.name).like("%.% Vocab"),
        )
    ).all()
    return [topic for topic in rows if topic.id is not None and pack_code(topic.name) is not None]


def _pack_ids(session: Session) -> tuple[list[int], list[int]]:
    """(premium pack ids, free pack ids)."""
    premium: list[int] = []
    free: list[int] = []
    for topic in public_packs(session):
        (premium if is_premium_pack(topic) else free).append(int(topic.id or 0))
    return premium, free


def locked_concept_ids_query(session: Session, user: Optional[User]):
    """The cards a user may not start: in a premium pack and in no free pack, as their learning
    language orders the packs. None when the user has every pack (nothing to exclude)."""
    if has_all_packs(session, user):
        return None
    premium, free = _pack_ids(session)
    if not premium:
        return None
    links = pack_links(getattr(user, "lang_learning", None))
    query = select(links.c.concept_id).where(links.c.topic_id.in_(premium))
    if free:
        query = query.where(
            links.c.concept_id.not_in(select(links.c.concept_id).where(links.c.topic_id.in_(free)))
        )
    return query


def drop_locked(session: Session, user: Optional[User], concept_ids: list[int]) -> list[int]:
    """``concept_ids`` without the cards the user may not start, in the same order."""
    locked_query = locked_concept_ids_query(session, user)
    if locked_query is None or not concept_ids:
        return concept_ids
    locked_ids = locked_query.subquery()
    locked = set(
        session.exec(select(locked_ids.c.concept_id).where(locked_ids.c.concept_id.in_(concept_ids))).all()
    )
    return [i for i in concept_ids if i not in locked]


class FreePackProgress(NamedTuple):
    pack: str
    next: str
    started: int
    total: int

    @property
    def finished(self) -> bool:
        return self.started >= self.total


def free_pack_progress(
    session: Session, user: User, *, native: str, learning: str
) -> Optional[FreePackProgress]:
    """How far a free user is in the free packs they follow: the last of them, the premium pack
    after it, and the cards started. None without such a pack, and for who has every pack.

    Counts the cards a lesson can bring: those with a lemma in both languages.
    """
    if has_all_packs(session, user):
        return None
    packs = sorted(public_packs(session), key=lambda topic: pack_rank(topic.name) or 0)
    locked = next((topic for topic in packs if is_premium_pack(topic)), None)
    followed = set(
        session.exec(
            select(UserTopic.topic_id).where(
                UserTopic.user_id == user.id, col(UserTopic.subscribed).is_(True)
            )
        ).all()
    )
    mine = [topic for topic in packs if topic.id in followed and not is_premium_pack(topic)]
    if locked is None or not mine:
        return None
    links = pack_links(learning)
    cards = (
        select(links.c.concept_id)
        .where(
            links.c.topic_id.in_([topic.id for topic in mine]),
            links.c.concept_id.in_(select(Lemma.concept_id).where(Lemma.language_code == native)),
            links.c.concept_id.in_(select(Lemma.concept_id).where(Lemma.language_code == learning)),
        )
        .distinct()
    )
    started = (
        select(Lemma.concept_id)
        .join(UserLemmaScript, col(UserLemmaScript.lemma_id) == col(Lemma.id))
        .where(
            UserLemmaScript.user_id == user.id,
            Lemma.language_code == learning,
            or_(col(UserLemmaScript.leitner_bin) > 0, col(UserLemmaScript.last_review_time).is_not(None)),
        )
    )
    total = session.exec(select(func.count()).select_from(cards.subquery())).one()
    left = session.exec(
        select(func.count()).select_from(
            cards.where(links.c.concept_id.not_in(started)).subquery()
        )
    ).one()
    if total == 0:
        return None
    return FreePackProgress(
        pack=pack_code(mine[-1].name) or "",
        next=pack_code(locked.name) or "",
        started=total - left,
        total=total,
    )
