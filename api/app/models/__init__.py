"""
Models package - imports all models for backward compatibility.
"""
# Import enums first
from app.models.enums import CEFRLevel, TopicVisibility, LemmaEntryKind, LemmaGender

# Import all models
from app.models.topic import Topic
from app.models.concept import Concept
from app.models.language import Language
from app.models.lemma import Lemma
from app.models.lemma_word import LemmaWord
from app.models.script import Script
from app.models.language_script import LanguageScript
from app.models.lemma_script import LemmaScript
from app.models.grammar_breakdown import GrammarBreakdown
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.grammar_article import GrammarArticle
from app.models.user import User
from app.models.user_auth_identity import UserAuthIdentity
from app.models.user_lemma_script import UserLemmaScript
from app.models.exercise import Exercise
from app.models.lesson import Lesson
from app.models.user_topic import UserTopic
from app.models.concept_topic import ConceptTopic
from app.models.concept_creation_log import ConceptCreationLog
from app.models.flashcard_export_log import FlashcardExportLog
from app.models.grammar_breakdown_usage_log import GrammarBreakdownUsageLog
from app.models.user_notification import UserNotification
from app.models.user_device_token import UserDeviceToken
from app.models.trophy import Trophy
from app.models.subscription import Subscription
from app.models.content_report import ContentReport
from app.models.user_grammar import UserGrammar
from app.models.user_grammar_read_event import UserGrammarReadEvent
from app.models.user_user import UserUser

# For backward compatibility: allow importing from models.models
# This maintains existing imports like "from app.models.models import Concept"
import sys
from types import ModuleType

# Create a models module that mimics the old models.py structure
_models_module = ModuleType('app.models.models')
_models_module.CEFRLevel = CEFRLevel
_models_module.TopicVisibility = TopicVisibility
_models_module.LemmaEntryKind = LemmaEntryKind
_models_module.LemmaGender = LemmaGender
_models_module.Topic = Topic
_models_module.Concept = Concept
_models_module.Language = Language
_models_module.Lemma = Lemma
_models_module.LemmaWord = LemmaWord
_models_module.Script = Script
_models_module.LanguageScript = LanguageScript
_models_module.LemmaScript = LemmaScript
_models_module.GrammarBreakdown = GrammarBreakdown
_models_module.GrammarCatalog = GrammarCatalog
_models_module.GrammarCatalogLemma = GrammarCatalogLemma
_models_module.GrammarArticle = GrammarArticle
_models_module.User = User
_models_module.UserAuthIdentity = UserAuthIdentity
_models_module.UserLemmaScript = UserLemmaScript
_models_module.Exercise = Exercise
_models_module.Lesson = Lesson
_models_module.UserTopic = UserTopic
_models_module.ConceptTopic = ConceptTopic
_models_module.ConceptCreationLog = ConceptCreationLog
_models_module.FlashcardExportLog = FlashcardExportLog
_models_module.GrammarBreakdownUsageLog = GrammarBreakdownUsageLog
_models_module.UserNotification = UserNotification
_models_module.UserDeviceToken = UserDeviceToken
_models_module.Trophy = Trophy
_models_module.Subscription = Subscription
_models_module.ContentReport = ContentReport
_models_module.UserGrammar = UserGrammar
_models_module.UserGrammarReadEvent = UserGrammarReadEvent
_models_module.UserUser = UserUser

# Add to sys.modules so imports work
sys.modules['app.models.models'] = _models_module

__all__ = [
    'CEFRLevel',
    'TopicVisibility',
    'LemmaEntryKind',
    'LemmaGender',
    'Topic',
    'Concept',
    'Language',
    'Lemma',
    'LemmaWord',
    'Script',
    'LanguageScript',
    'LemmaScript',
    'GrammarBreakdown',
    'GrammarCatalog',
    'GrammarCatalogLemma',
    'GrammarArticle',
    'User',
    'UserAuthIdentity',
    'UserLemmaScript',
    'Exercise',
    'Lesson',
    'UserTopic',
    'ConceptTopic',
    'ConceptCreationLog',
    'FlashcardExportLog',
    'GrammarBreakdownUsageLog',
    'UserNotification',
    'UserDeviceToken',
    'Trophy',
    'Subscription',
    'ContentReport',
    'UserGrammar',
    'UserGrammarReadEvent',
    'UserUser',
]

