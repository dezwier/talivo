"""
Leaderboard aggregations.

Two public "running period" helpers (`get_*_leaderboard_data`) and two
"by language for closed period" helpers (`*_by_language`) used by the
trophy awarding flow. Both cover unique-word counts — learning words
(practiced cards in learning or graduated bins) and graduated words
(`graduated_at` in the window) — at different aggregation grains. Words are
counted on word cards only (`Concept.kind`).

Symbols, phrases and rules have the same two rankings (`get_learning_leaderboard_data`,
`get_graduated_leaderboard_data` and their `*_by_language` forms take the
subject): they count cards, a symbol card, a sentence card or a theory card being
one thing to know. A sentence card written in several scripts counts once. A symbol card is shared by the languages that write the symbol, so a
practiced symbol counts for the language of the lesson it was practiced in,
and a graduated one for the language it was first learned in.
"""
from __future__ import annotations

from collections import defaultdict
from datetime import datetime, timezone
from typing import Iterable, List, Optional, Tuple

from sqlalchemy.orm import aliased
from sqlmodel import Session, select

from app.models.enums import CardKind
from app.models.models import Concept, Exercise, Lemma, Lesson, TheoryCard, User, UserSymbolCard, UserTheoryCard
from app.models.user_lemma_script import UserLemmaScript
from app.services.lemma_service.script import build_default_script_text_subquery
from app.utils.text_utils import iter_word_tokens


def _aggregate_unique_word_counts(
    rows: Iterable,
    *,
    by_language: bool,
) -> List[Tuple]:
    """Count distinct tokens from ``(user_id, language_code, term)`` rows."""
    if by_language:
        buckets: dict[tuple[int, str], set[str]] = defaultdict(set)
        for row in rows:
            buckets[(int(row.user_id), str(row.language_code))].update(
                iter_word_tokens(row.term)
            )
        return [
            (uid, lang, len(words))
            for (uid, lang), words in buckets.items()
            if words
        ]
    buckets_user: dict[int, set[str]] = defaultdict(set)
    for row in rows:
        buckets_user[int(row.user_id)].update(iter_word_tokens(row.term))
    return [(uid, len(words)) for uid, words in buckets_user.items() if words]


def _learning_word_term_rows(
    session: Session,
    time_frame_start: Optional[datetime],
    time_frame_end: Optional[datetime],
    language_filter: Optional[List[str]],
):
    """Default texts of word cards practiced in the window, in learning or graduated bins."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    default_text_subquery = build_default_script_text_subquery(language_filter)

    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            default_text_subquery.c.default_text.label("term"),
        )
        .select_from(Exercise)
        .join(
            user_lemma_alias,
            Exercise.user_lemma_script_id == user_lemma_alias.id,  # type: ignore[attr-defined]
        )
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .join(Concept, lemma_alias.concept_id == Concept.id)  # type: ignore[arg-type]
        .join(
            default_text_subquery,
            default_text_subquery.c.lemma_id == lemma_alias.id,
        )
        .join(User, user_lemma_alias.user_id == User.id)
        .where(
            user_lemma_alias.leitner_bin >= 1,
            Concept.kind == CardKind.WORDS.value,
        )
    )
    if language_filter:
        query = query.where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]
    if time_frame_start is not None:
        query = query.where(Exercise.start_time >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Exercise.start_time < time_frame_end)  # type: ignore[attr-defined]
    return session.exec(query).all()


def _graduated_word_term_rows(
    session: Session,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
):
    """Default texts of word cards whose ``graduated_at`` is in ``[period_start, period_end)``."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    default_text_subquery = build_default_script_text_subquery(language_filter)

    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            default_text_subquery.c.default_text.label("term"),
        )
        .select_from(user_lemma_alias)
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .join(Concept, lemma_alias.concept_id == Concept.id)  # type: ignore[arg-type]
        .join(
            default_text_subquery,
            default_text_subquery.c.lemma_id == lemma_alias.id,
        )
        .join(User, user_lemma_alias.user_id == User.id)
        .where(
            Concept.kind == CardKind.WORDS.value,
            user_lemma_alias.graduated_at.isnot(None),
            user_lemma_alias.graduated_at >= period_start,
            user_lemma_alias.graduated_at < period_end,
        )
    )
    if language_filter:
        query = query.where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]
    return session.exec(query).all()


def get_learning_words_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """Unique words among practiced learning and graduated cards in ``[start, end)``."""
    rows = _learning_word_term_rows(
        session, time_frame_start, time_frame_end, language_filter
    )
    return _aggregate_unique_word_counts(rows, by_language=False)


def get_graduated_words_in_period_leaderboard_data(
    session: Session,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
) -> List[Tuple[int, int]]:
    """Unique words among cards with ``graduated_at`` in ``[period_start, period_end)``."""
    rows = _graduated_word_term_rows(
        session, period_start, period_end, language_filter
    )
    return _aggregate_unique_word_counts(rows, by_language=False)


def get_graduated_words_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """Running graduated-words count: ``[time_frame_start, time_frame_end or now)``."""
    if time_frame_start is None:
        return []
    end = time_frame_end if time_frame_end is not None else datetime.now(timezone.utc)
    return get_graduated_words_in_period_leaderboard_data(
        session, time_frame_start, end, language_filter
    )


def get_learning_words_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Unique learning + graduated words per (user, language) for a closed period."""
    rows = _learning_word_term_rows(session, period_start, period_end, None)
    return _aggregate_unique_word_counts(rows, by_language=True)


def get_graduated_words_in_period_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Unique graduated words per (user, language) for a closed period."""
    rows = _graduated_word_term_rows(session, period_start, period_end, None)
    return _aggregate_unique_word_counts(rows, by_language=True)


# ---------------------------------------------------------------------------
# Symbols, phrases and rules: cards counted, per subject
# ---------------------------------------------------------------------------


def _count_cards(rows: Iterable, *, by_language: bool) -> List[Tuple]:
    """Count distinct cards from ``(user_id, language_code, card_id)`` rows."""
    if by_language:
        buckets: dict[tuple[int, str], set[int]] = defaultdict(set)
        for user_id, language_code, card_id in rows:
            buckets[(int(user_id), str(language_code))].add(int(card_id))
        return [(uid, lang, len(cards)) for (uid, lang), cards in buckets.items()]
    per_user: dict[int, set[int]] = defaultdict(set)
    for user_id, _language_code, card_id in rows:
        per_user[int(user_id)].add(int(card_id))
    return [(uid, len(cards)) for uid, cards in per_user.items()]


def _learning_phrase_rows(
    session: Session,
    time_frame_start: Optional[datetime],
    time_frame_end: Optional[datetime],
    language_filter: Optional[List[str]],
):
    """``(user_id, language_code, lemma_id)`` of sentence cards practiced in the window, in
    learning or graduated bins."""
    query = (
        select(UserLemmaScript.user_id, Lemma.language_code, Lemma.id)
        .select_from(Exercise)
        .join(UserLemmaScript, Exercise.user_lemma_script_id == UserLemmaScript.id)  # type: ignore[arg-type]
        .join(Lemma, UserLemmaScript.lemma_id == Lemma.id)  # type: ignore[arg-type]
        .join(Concept, Lemma.concept_id == Concept.id)  # type: ignore[arg-type]
        .join(User, UserLemmaScript.user_id == User.id)  # type: ignore[arg-type]
        .where(UserLemmaScript.leitner_bin >= 1, Concept.kind == CardKind.SENTENCES.value)
    )
    if language_filter:
        query = query.where(Lemma.language_code.in_(language_filter))  # type: ignore[attr-defined]
    if time_frame_start is not None:
        query = query.where(Exercise.start_time >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Exercise.start_time < time_frame_end)  # type: ignore[attr-defined]
    return session.exec(query.distinct()).all()


def _graduated_phrase_rows(
    session: Session,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
):
    """``(user_id, language_code, lemma_id)`` of sentence cards graduated in the window."""
    query = (
        select(UserLemmaScript.user_id, Lemma.language_code, Lemma.id)
        .join(Lemma, UserLemmaScript.lemma_id == Lemma.id)  # type: ignore[arg-type]
        .join(Concept, Lemma.concept_id == Concept.id)  # type: ignore[arg-type]
        .join(User, UserLemmaScript.user_id == User.id)  # type: ignore[arg-type]
        .where(
            Concept.kind == CardKind.SENTENCES.value,
            UserLemmaScript.graduated_at.isnot(None),  # type: ignore[union-attr]
            UserLemmaScript.graduated_at >= period_start,  # type: ignore[operator]
            UserLemmaScript.graduated_at < period_end,  # type: ignore[operator]
        )
    )
    if language_filter:
        query = query.where(Lemma.language_code.in_(language_filter))  # type: ignore[attr-defined]
    return session.exec(query.distinct()).all()


# The subjects ranked by cards; words are ranked by their unique tokens.
_CARD_SUBJECTS = ("symbols", "phrases", "rules")


def _unknown_subject(subject: str) -> ValueError:
    return ValueError(f"Unknown subject: {subject}")


def _learning_card_rows(
    session: Session,
    subject: str,
    time_frame_start: Optional[datetime],
    time_frame_end: Optional[datetime],
    language_filter: Optional[List[str]],
):
    """``(user_id, language_code, card_id)`` of symbol, sentence or theory cards practiced in the
    window, in learning or graduated bins."""
    if subject == "phrases":
        return _learning_phrase_rows(session, time_frame_start, time_frame_end, language_filter)
    if subject == "symbols":
        language = Lesson.learning_language
        query = (
            select(UserSymbolCard.user_id, language, UserSymbolCard.id)
            .select_from(Exercise)
            .join(UserSymbolCard, Exercise.user_symbol_card_id == UserSymbolCard.id)  # type: ignore[arg-type]
            .join(Lesson, Exercise.lesson_id == Lesson.id)  # type: ignore[arg-type]
            .join(User, UserSymbolCard.user_id == User.id)  # type: ignore[arg-type]
            .where(UserSymbolCard.leitner_bin >= 1)
        )
    elif subject == "rules":
        language = TheoryCard.learning_language_code
        query = (
            select(UserTheoryCard.user_id, language, UserTheoryCard.id)
            .select_from(Exercise)
            .join(UserTheoryCard, Exercise.user_theory_card_id == UserTheoryCard.id)  # type: ignore[arg-type]
            .join(TheoryCard, UserTheoryCard.theory_card_id == TheoryCard.id)  # type: ignore[arg-type]
            .join(User, UserTheoryCard.user_id == User.id)  # type: ignore[arg-type]
            .where(UserTheoryCard.leitner_bin >= 1)
        )
    else:
        raise _unknown_subject(subject)
    if language_filter:
        query = query.where(language.in_(language_filter))  # type: ignore[attr-defined]
    if time_frame_start is not None:
        query = query.where(Exercise.start_time >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Exercise.start_time < time_frame_end)  # type: ignore[attr-defined]
    return session.exec(query.distinct()).all()


def _graduated_card_rows(
    session: Session,
    subject: str,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
):
    """``(user_id, language_code, card_id)`` of symbol, sentence or theory cards graduated in the
    window."""
    if subject == "phrases":
        return _graduated_phrase_rows(session, period_start, period_end, language_filter)
    if subject == "symbols":
        card = UserSymbolCard
        language = UserSymbolCard.language_code
        query = select(card.user_id, language, card.id).join(User, card.user_id == User.id)  # type: ignore[arg-type]
    elif subject == "rules":
        card = UserTheoryCard
        language = TheoryCard.learning_language_code
        query = (
            select(card.user_id, language, card.id)
            .join(TheoryCard, card.theory_card_id == TheoryCard.id)  # type: ignore[arg-type]
            .join(User, card.user_id == User.id)  # type: ignore[arg-type]
        )
    else:
        raise _unknown_subject(subject)
    query = query.where(
        card.graduated_at.isnot(None),  # type: ignore[union-attr]
        card.graduated_at >= period_start,  # type: ignore[operator]
        card.graduated_at < period_end,  # type: ignore[operator]
    )
    if language_filter:
        query = query.where(language.in_(language_filter))  # type: ignore[attr-defined]
    return session.exec(query).all()


def get_learning_leaderboard_data(
    session: Session,
    subject: str,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """What each user practiced of ``subject`` in ``[start, end)``: unique words, or cards."""
    if subject == "words":
        return get_learning_words_leaderboard_data(session, time_frame_start, language_filter, time_frame_end)
    rows = _learning_card_rows(session, subject, time_frame_start, time_frame_end, language_filter)
    return _count_cards(rows, by_language=False)


def get_graduated_leaderboard_data(
    session: Session,
    subject: str,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """What each user graduated of ``subject`` in ``[start, end or now)``: unique words, or cards."""
    if subject == "words":
        return get_graduated_words_leaderboard_data(session, time_frame_start, language_filter, time_frame_end)
    if subject not in _CARD_SUBJECTS:
        raise _unknown_subject(subject)
    if time_frame_start is None:
        return []
    end = time_frame_end if time_frame_end is not None else datetime.now(timezone.utc)
    rows = _graduated_card_rows(session, subject, time_frame_start, end, language_filter)
    return _count_cards(rows, by_language=False)


def get_learning_leaderboard_data_by_language(
    session: Session,
    subject: str,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Practiced ``subject`` per (user, language) for a closed period."""
    if subject == "words":
        return get_learning_words_leaderboard_data_by_language(session, period_start, period_end)
    rows = _learning_card_rows(session, subject, period_start, period_end, None)
    return _count_cards(rows, by_language=True)


def get_graduated_leaderboard_data_by_language(
    session: Session,
    subject: str,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Graduated ``subject`` per (user, language) for a closed period."""
    if subject == "words":
        return get_graduated_words_in_period_leaderboard_data_by_language(session, period_start, period_end)
    rows = _graduated_card_rows(session, subject, period_start, period_end, None)
    return _count_cards(rows, by_language=True)
