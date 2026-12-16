"""level_words: the words of a level's preset decks, in deck order, own level then below."""

from factories import ensure_lang, ensure_script, make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import Concept, Lemma, LemmaScript
from app.models.topic import Topic
from app.services.course_service.vocabulary import level_words


def _deck(session: Session, name: str, words: list[str], *, language: str = "en",
          visibility: TopicVisibility = TopicVisibility.PUBLIC, user_id: int) -> None:
    topic = Topic(name=name, visibility=visibility, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.flush()
    script_id = ensure_script(session, language)
    for position, word in enumerate(words):
        concept = Concept(user_id=user_id, term=word)
        session.add(concept)
        session.flush()
        lemma = Lemma(concept_id=concept.id, language_code=language, status="active", source="test")
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text=word))
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id, position=position))
    session.flush()


def test_level_words_order_and_caps():
    with Session(engine) as session:
        ensure_lang(session, "en")
        uid = make_user(session, prefix="lw").id
        _deck(session, "A1.10 Vocab", ["d"], user_id=uid)
        _deck(session, "A1.2 Vocab", ["c"], user_id=uid)
        _deck(session, "A1.1 Vocab", ["a", "b"], user_id=uid)
        _deck(session, "A2.1 Vocab", ["e", "f"], user_id=uid)
        session.commit()
        assert level_words(session, learning_code="en", cefr="A2", own=1, below=3) == ["e", "a", "b", "c"]
        assert level_words(session, learning_code="en", cefr="A1") == ["a", "b", "c", "d"]
        assert level_words(session, learning_code="en", cefr="A1", own=2) == ["a", "b"]


def test_level_words_ignores_private_topics_and_other_languages():
    with Session(engine) as session:
        ensure_lang(session, "en")
        ensure_lang(session, "fr")
        uid = make_user(session, prefix="lw2").id
        _deck(session, "B1.1 Vocab", ["x"], user_id=uid)
        _deck(session, "B1.2 Vocab", ["secret"], visibility=TopicVisibility.PRIVATE, user_id=uid)
        _deck(session, "B1.3 Vocab", ["le"], language="fr", user_id=uid)
        session.commit()
        assert level_words(session, learning_code="en", cefr="B1") == ["x"]
        assert level_words(session, learning_code="fr", cefr="B1") == ["le"]
