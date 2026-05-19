"""
Model enums.
"""
from enum import Enum


class UserCardStatus(str, Enum):
    """Status enum for UserCard."""
    NEW = "new"
    LEARNING = "learning"
    REVIEW = "review"
    MASTERED = "mastered"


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


class TopicShareStatus(str, Enum):
    """Share request status for user-topic relation."""
    NONE = "none"
    PENDING = "pending"
    ACCEPTED = "accepted"
    DECLINED = "declined"
    CANCELLED = "cancelled"


class AuthProvider(str, Enum):
    """Authentication provider for linked identities."""
    PASSWORD = "password"
    GOOGLE = "google"
    APPLE = "apple"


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


class LemmaEntryKind(str, Enum):
    """Entry kind for lemma surface text."""
    WORD = "word"
    PHRASE = "phrase"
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

