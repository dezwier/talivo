"""
Model enums.
"""
from enum import Enum


class CEFRLevel(str, Enum):
    """CEFR language proficiency levels."""
    A1 = "A1"
    A2 = "A2"
    B1 = "B1"
    B2 = "B2"
    C1 = "C1"
    C2 = "C2"


class TopicVisibility(str, Enum):
    """Topic visibility enum."""
    PUBLIC = "public"
    PRIVATE = "private"


class TopicWordType(str, Enum):
    """Deck kind for topics: vocabulary words vs sentence decks."""
    WORDS = "words"
    SENTENCES = "sentences"


class CardKind(str, Enum):
    """Where a card lives: the Words subject or the sentence cards (Phrases).

    Not its format: a card's part of speech (`concept.word_type`) stays whatever it is.
    """
    WORDS = "words"
    SENTENCES = "sentences"


class TopicShareStatus(str, Enum):
    """Share request status for user-topic relation."""
    NONE = "none"
    PENDING = "pending"
    ACCEPTED = "accepted"
    DECLINED = "declined"
    CANCELLED = "cancelled"


class ExerciseType(str, Enum):
    """Exercise type enum for learning exercises."""
    DISCOVERY = "discovery"
    SUMMARY = "summary"
    MATCH_INFO_IMAGE = "match_info_image"
    MATCH_AUDIO_IMAGE = "match_audio_image"
    MATCH_IMAGE_INFO = "match_image_info"
    MATCH_IMAGE_AUDIO = "match_image_audio"
    MATCH_DESCRIPTION_PHRASE = "match_description_phrase"
    MATCH_PHRASE_DESCRIPTION = "match_phrase_description"
    SCAFFOLD_FROM_IMAGE = "scaffold_from_image"
    CLOSE_EXERCISE = "close_exercise"
    CLOSE_FREE_EXERCISE = "close_free_exercise"
    SWIPE_EXERCISE = "swipe_exercise"
    THEORY_DISCOVERY = "theory_discovery"
    THEORY_QUESTION = "theory_question"
    SYMBOL_DISCOVERY = "symbol_discovery"
    SYMBOL_MATCH = "symbol_match"
    SYMBOL_TRACE = "symbol_trace"
    SYMBOL_DRAW = "symbol_draw"


class LemmaEntryKind(str, Enum):
    """Entry kind for lemma surface text."""
    WORD = "word"
    SENTENCE = "sentence"


class LemmaGender(str, Enum):
    """Broad grammatical-gender set across languages."""
    MASCULINE = "masculine"
    FEMININE = "feminine"
    NEUTER = "neuter"
    COMMON = "common"
    UTER = "uter"
    ANIMATE = "animate"
    INANIMATE = "inanimate"
    PERSONAL = "personal"
    IMPERSONAL = "impersonal"
    VIRILE = "virile"
    NONVIRILE = "nonvirile"
    HUMAN = "human"
    NONHUMAN = "nonhuman"
    OTHER = "other"



class LemmaWordVariantKind(str, Enum):
    """Why a word lemma has a second form; the headword is always the first one."""
    FEMININE = "feminine"      # person noun: headword male, variant female (mokytojas / mokytoja)
    PERFECTIVE = "perfective"  # verb aspect pair: headword ongoing, variant completed (daryti / padaryti)
    FORMAL = "formal"          # pronoun or greeting: headword informal, variant formal (tu / jūs)
    VEHICLE = "vehicle"        # verb of motion: headword on foot, variant by vehicle (eiti / važiuoti)
