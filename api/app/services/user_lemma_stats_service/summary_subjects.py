"""Symbols, phrases and rules in a user's per-language summary, beside the words."""

from typing import Iterable, Optional

from sqlalchemy import case
from sqlmodel import Session, func, select

from app.models.enums import CardKind
from app.models.models import Concept, Exercise, Lemma, Lesson, TheoryCard, User, UserSymbolCard, UserTheoryCard
from app.models.user_lemma_script import UserLemmaScript
from app.schemas.user_lemma_script import LanguageStat
from app.services.course_service.read import has_course
from app.services.platform_config import get_leitner_graduation_bin
from app.services.symbol_service.content import has_symbols
from app.services.symbol_service.progress import cards_by_key


def _symbol_languages(session: Session, user_id: int) -> set[str]:
    """Languages the user learned symbols in: where a card was first learned, and any language
    a lesson with symbols was in (a symbol card is shared by the languages that write it)."""
    stored = session.exec(
        select(UserSymbolCard.language_code).where(UserSymbolCard.user_id == user_id).distinct()
    ).all()
    practiced = session.exec(
        select(Lesson.learning_language)
        .join(Exercise, Exercise.lesson_id == Lesson.id)  # type: ignore[arg-type]
        .where(Lesson.user_id == user_id, Exercise.user_symbol_card_id.isnot(None))  # type: ignore[union-attr]
        .distinct()
    ).all()
    return {code for code in [*stored, *practiced] if code}


def _rule_counts(session: Session, user_id: int, graduation_bin: int) -> dict[str, tuple[int, int]]:
    """Language -> (rules in play, rules graduated)."""
    rows = session.exec(
        select(
            TheoryCard.learning_language_code,
            func.count(UserTheoryCard.id),  # type: ignore[arg-type]
            func.sum(case((UserTheoryCard.leitner_bin >= graduation_bin, 1), else_=0)),
        )
        .join(TheoryCard, UserTheoryCard.theory_card_id == TheoryCard.id)  # type: ignore[arg-type]
        .where(UserTheoryCard.user_id == user_id, UserTheoryCard.leitner_bin >= 1)
        .group_by(TheoryCard.learning_language_code)
    ).all()
    return {language: (int(learning or 0), int(graduated or 0)) for language, learning, graduated in rows}


def _phrase_counts(session: Session, user_id: int, graduation_bin: int) -> dict[str, tuple[int, int]]:
    """Language -> (phrases in play, phrases graduated); a card in several scripts counts once."""
    graduated = case((UserLemmaScript.leitner_bin >= graduation_bin, Lemma.id))
    rows = session.exec(
        select(
            Lemma.language_code,
            func.count(func.distinct(Lemma.id)),
            func.count(func.distinct(graduated)),
        )
        .select_from(UserLemmaScript)
        .join(Lemma, UserLemmaScript.lemma_id == Lemma.id)  # type: ignore[arg-type]
        .join(Concept, Lemma.concept_id == Concept.id)  # type: ignore[arg-type]
        .where(
            UserLemmaScript.user_id == user_id,
            UserLemmaScript.leitner_bin >= 1,
            Concept.kind == CardKind.SENTENCES.value,
        )
        .group_by(Lemma.language_code)
    ).all()
    return {language: (int(learning), int(done)) for language, learning, done in rows}


def add_phrases(
    session: Session,
    *,
    user_id: int,
    stats: Iterable[LanguageStat],
    visible_language_codes: Optional[list[str]],
) -> list[LanguageStat]:
    """``stats`` with each language's phrases filled in, and a row added for a language the user
    learns phrases in that has none yet."""
    by_code = {stat.language_code: stat for stat in stats}
    for code, (learning, graduated) in _phrase_counts(session, user_id, get_leitner_graduation_bin()).items():
        stat = by_code.get(code)
        if stat is None:
            if visible_language_codes and code not in visible_language_codes:
                continue
            stat = by_code[code] = LanguageStat(language_code=code, lemma_count=0, exercise_count=0, lesson_count=0)
        stat.phrases_learning_count = learning
        stat.phrases_graduated_count = graduated
    return [by_code[code] for code in sorted(by_code)]


def add_symbols_and_rules(
    session: Session,
    *,
    user_id: int,
    stats: Iterable[LanguageStat],
    visible_language_codes: Optional[list[str]],
) -> list[LanguageStat]:
    """``stats`` with each language's symbols and rules filled in, and a row added for a language
    the user learns only symbols or rules in."""
    by_code = {stat.language_code: stat for stat in stats}
    # Graduated as a word is: at or above the graduation bin now.
    graduation_bin = get_leitner_graduation_bin()
    rules = _rule_counts(session, user_id, graduation_bin)
    # Symbols count where the user learned symbols: a card shared with a language they have
    # not studied symbols in (a Cyrillic letter learned in Ukrainian, for Russian) is not shown
    # there until they do; from then on that language shows all of its symbols they know.
    symbol_languages = {code for code in _symbol_languages(session, user_id) if has_symbols(code)}
    wanted = set(by_code) | set(rules) | symbol_languages
    if visible_language_codes:
        wanted &= set(visible_language_codes) | set(by_code)
    user = session.get(User, user_id)
    native = ((user.lang_native if user else None) or "").lower()
    for code in sorted(wanted):
        symbols_learning = symbols_graduated = 0
        if code in symbol_languages:
            cards = {card.id: card for card in cards_by_key(session, user_id, code).values()}.values()
            symbols_learning = sum(1 for card in cards if (card.leitner_bin or 0) >= 1)
            symbols_graduated = sum(1 for card in cards if (card.leitner_bin or 0) >= graduation_bin)
        rules_learning, rules_graduated = rules.get(code, (0, 0))
        stat = by_code.get(code)
        if stat is None:
            if not (symbols_learning or rules_learning):
                continue
            stat = by_code[code] = LanguageStat(language_code=code, lemma_count=0, exercise_count=0, lesson_count=0)
        stat.has_symbols = code in symbol_languages
        stat.symbols_learning_count = symbols_learning
        stat.symbols_graduated_count = symbols_graduated
        stat.has_rules = rules_learning > 0 or bool(
            native and has_course(session, user_id=user_id, native=native, learning=code)
        )
        stat.rules_learning_count = rules_learning
        stat.rules_graduated_count = rules_graduated
    return [by_code[code] for code in sorted(by_code)]
