"""What the Symbols API shows: the board of a language's decks with the user's state."""
from datetime import datetime
from typing import Optional

from sqlmodel import Session, select

from app.models.enums import LemmaEntryKind
from app.models.models import LanguageScript, Lemma, LemmaScript, Script, UserSymbolCard
from app.schemas.symbols import (
    SymbolBoardResponse,
    SymbolDeckResponse,
    SymbolExampleResponse,
    SymbolGroupResponse,
    SymbolResponse,
)
from app.script_config import handwriting_model
from app.services.platform_config.service import (
    get_leitner_graduation_bin,
    get_leitner_review_bin_8_plus_hours,
    get_leitner_review_intervals_hours,
)
from app.services.symbol_service.content import Deck, _code, decks_for


def _cards(session: Session, user_id: int, language: str) -> dict[str, UserSymbolCard]:
    rows = session.exec(
        select(UserSymbolCard).where(
            UserSymbolCard.user_id == user_id, UserSymbolCard.language_code == language
        )
    ).all()
    return {row.symbol_key: row for row in rows}


# Scripts whose letters stand side by side in a word, so one can be coloured on its own. Not the
# scripts that stack signs on a letter (Thai, Devanagari): colouring the letter would cut them off.
_MARKED_SCRIPTS = frozenset({"hiragana", "katakana", "cyrillic", "greek", "hebrew", "hangul", "arabic", "geez"})


def _mark(deck: Deck, s) -> Optional[int]:
    """Where the symbol is in its example: as the deck says, else where the word first has it."""
    if s.example.mark is not None:
        return s.example.mark
    if deck.script_code not in _MARKED_SCRIPTS:
        return None
    at = s.example.text.find(s.symbol.replace("ـ", ""))
    return at if at >= 0 else None


def example_meanings(
    session: Session, decks: list[Deck], *, learning: str, native: str
) -> dict[tuple[str, str], str]:
    """(example script code, example text) -> the word in the native language, for the examples
    that are a word card of the learning language: the lemma with that text in that script, then
    the native lemma of the same concept in its default script. Two queries for all decks; an
    example that is no card, or has no native lemma, is not in the result. Of several words
    written the same (homonyms), the oldest one with a native lemma is taken."""
    wanted = {(d.example_script, s.example.text) for d in decks for s in d.symbols if s.example}
    if not wanted or not native:
        return {}
    found = session.exec(
        select(Script.code, LemmaScript.text, Lemma.concept_id)
        .join(Lemma, Lemma.id == LemmaScript.lemma_id)
        .join(Script, Script.id == LemmaScript.script_id)
        .where(
            Lemma.language_code == learning,
            Lemma.entry_kind == LemmaEntryKind.WORD.value,
            Script.code.in_({code for code, _ in wanted}),  # type: ignore[attr-defined]
            LemmaScript.text.in_({text for _, text in wanted}),  # type: ignore[attr-defined]
        )
        .order_by(Lemma.id)
    ).all()
    concepts: dict[tuple[str, str], list[int]] = {}
    for code, text, concept_id in found:
        if (code, text) in wanted:
            concepts.setdefault((code, text), []).append(concept_id)
    if not concepts:
        return {}
    translations: dict[int, str] = {}
    for concept_id, text in session.exec(
        select(Lemma.concept_id, LemmaScript.text)
        .join(LemmaScript, LemmaScript.lemma_id == Lemma.id)
        .join(
            LanguageScript,
            (LanguageScript.language_code == Lemma.language_code)
            & (LanguageScript.script_id == LemmaScript.script_id),
        )
        .where(
            Lemma.language_code == native,
            Lemma.concept_id.in_({c for ids in concepts.values() for c in ids}),  # type: ignore[attr-defined]
            LanguageScript.is_default == True,  # noqa: E712
        )
        .order_by(Lemma.id)
    ).all():
        if (text or "").strip():
            translations.setdefault(concept_id, text)
    meanings: dict[tuple[str, str], str] = {}
    for key, concept_ids in concepts.items():
        meaning = next((translations[c] for c in concept_ids if c in translations), None)
        if meaning is not None:
            meanings[key] = meaning
    return meanings


def _in_deck(card: Optional[UserSymbolCard]) -> bool:
    return card is not None and card.leitner_bin > 0


def _due(card: Optional[UserSymbolCard], now: datetime) -> bool:
    return _in_deck(card) and card.next_review_at is not None and card.next_review_at <= now


def board(
    session: Session, user_id: int, learning: str, native: str, *, now: Optional[datetime] = None
) -> Optional[SymbolBoardResponse]:
    """The language's decks, groups and symbols with the user's Leitner state; None when the
    language has no symbols. Three queries, whatever the number of symbols."""
    learning, native = _code(learning), _code(native)
    decks = decks_for(learning)
    if not decks:
        return None
    now = now or datetime.utcnow()
    cards = _cards(session, user_id, learning)
    meanings = example_meanings(session, decks, learning=learning, native=native)

    def shown(deck: Deck, s) -> SymbolResponse:
        card = cards.get(s.key)
        example = None
        if s.example is not None:
            example = SymbolExampleResponse(
                text=s.example.text, romanization=s.example.romanization,
                meaning=meanings.get((deck.example_script, s.example.text)), mark=_mark(deck, s),
            )
        return SymbolResponse(
            key=s.key, symbol=s.symbol, romanization=s.romanization, label=s.label,
            trace_only=deck.trace_only,
            accept=list(s.accept), silent=s.silent, example=example,
            in_deck=_in_deck(card), leitner_bin=card.leitner_bin if card else 0,
            graduated=bool(card and card.graduated_at is not None), due=_due(card, now),
        )

    return SymbolBoardResponse(
        learning_language=learning,
        handwriting_model=next(
            (m for m in (handwriting_model(deck.script_code, learning) for deck in decks) if m), None
        ),
        decks=[
            SymbolDeckResponse(
                key=deck.deck, name=deck.name, script_code=deck.script_code,
                groups=[
                    SymbolGroupResponse(key=g.key, kind=g.kind, symbols=[shown(deck, s) for s in g.symbols])
                    for g in deck.groups
                ],
            )
            for deck in decks
        ],
        graduation_bin=get_leitner_graduation_bin(),
        review_intervals_hours=get_leitner_review_intervals_hours(),
        review_interval_bin_8_plus_hours=get_leitner_review_bin_8_plus_hours(),
    )
