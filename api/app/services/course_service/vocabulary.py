"""The words of a level's preset decks, so a theory card's examples use words the learner studies."""

from sqlmodel import Session, select

from app.models.enums import TopicVisibility
from app.models.models import Lemma
from app.models.topic import Topic
from app.services.concept_service.cefr_topics import pack_number, parse_cefr_vocab_topic_name
from app.services.pack_view import pack_links
from app.services.lemma_service.script import build_default_script_text_subquery

__all__ = ["level_words"]

_LEVELS = ["A1", "A2", "B1", "B2", "C1", "C2"]
_LAST = 1 << 30


def _one_level(session: Session, learning_code: str, level: str, limit: int) -> list[str]:
    """Up to `limit` default-script texts of the public `{level}.{n} Vocab` decks, in pack number
    order, then deck position, then concept id."""
    topics = {
        topic.id: topic.name
        for topic in session.exec(select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)).all()
        if parse_cefr_vocab_topic_name(topic.name) == level
    }
    if not topics or limit <= 0:
        return []
    text = build_default_script_text_subquery([learning_code])
    links = pack_links(learning_code)
    rows = session.exec(
        select(links.c.topic_id, links.c.position, Lemma.concept_id, Lemma.id, text.c.default_text)
        .select_from(links)
        .join(Lemma, Lemma.concept_id == links.c.concept_id)
        .join(text, text.c.lemma_id == Lemma.id)
        .where(links.c.topic_id.in_(list(topics)), Lemma.language_code == learning_code)
    ).all()

    def order(row) -> tuple:
        number = pack_number(topics[row[0]])
        return (
            number if number is not None else 0,
            row[0],
            row[1] if row[1] is not None else _LAST,
            row[2],
            row[3],
        )

    words: list[str] = []
    for row in sorted(rows, key=order):
        word = (row[4] or "").strip()
        if word and word not in words:
            words.append(word)
            if len(words) >= limit:
                break
    return words


def level_words(
    session: Session, *, learning_code: str, cefr: str, own: int = 200, below: int = 100
) -> list[str]:
    """Words of the learning language in the preset decks of `cefr` (up to `own`), then those of
    the levels below, nearest first (up to `below` more). No duplicates."""
    level = (cefr or "").strip().upper()
    if level not in _LEVELS:
        return []
    code = learning_code.strip().lower()
    result = _one_level(session, code, level, own)
    seen = set(result)
    extra: list[str] = []
    for lower in reversed(_LEVELS[: _LEVELS.index(level)]):
        if len(extra) >= below:
            break
        for word in _one_level(session, code, lower, below + len(seen)):
            if word not in seen:
                seen.add(word)
                extra.append(word)
                if len(extra) >= below:
                    break
    return result + extra
