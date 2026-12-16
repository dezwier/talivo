"""
Models module - re-exports all models for backward compatibility.

This module maintains backward compatibility for imports like:
    from app.models.models import Concept

All models are now in separate files in the models package.
"""
# Re-export everything from the models package
from app.models.ai_image_caption_usage_log import AiImageCaptionUsageLog
from app.models.card_setup_state import CardSetupState
from app.models.concept import Concept
from app.models.concept_creation_log import ConceptCreationLog
from app.models.concept_image import ConceptImage
from app.models.concept_topic import ConceptTopic
from app.models.content_report import ContentReport
from app.models.course_catalog_failure import CourseCatalogFailure
from app.models.enums import CEFRLevel, LemmaEntryKind, LemmaGender, TopicVisibility
from app.models.example_audio import ExampleAudio
from app.models.exercise import Exercise
from app.models.flashcard_export import FlashcardExport
from app.models.flashcard_export_log import FlashcardExportLog
from app.models.grammar_article import GrammarArticle  # noqa: F401 — re-exported via __all__
from app.models.grammar_breakdown import GrammarBreakdown
from app.models.grammar_catalog import GrammarCatalog  # noqa: F401 — re-exported via __all__
from app.models.grammar_catalog_lemma import GrammarCatalogLemma  # noqa: F401 — re-exported via __all__
from app.models.grammar_question import GrammarQuestion  # noqa: F401 — re-exported via __all__
from app.models.language import Language
from app.models.language_script import LanguageScript
from app.models.lemma import Lemma
from app.models.lemma_audio import LemmaAudio
from app.models.lemma_script import LemmaScript
from app.models.lemma_version import LemmaVersion
from app.models.lemma_word import LemmaWord
from app.models.lesson import Lesson
from app.models.script import Script
from app.models.shop import ShopOrder, ShopOrderItem, ShopProduct, ShopWaitlist
from app.models.subscription import Subscription
from app.models.theory_card import TheoryCard
from app.models.theory_question import TheoryQuestion
from app.models.topic import Topic
from app.models.trophy import Trophy
from app.models.user import User
from app.models.user_course import UserCourse
from app.models.user_device_token import UserDeviceToken
from app.models.user_grammar import UserGrammar
from app.models.user_grammar_catalog import UserGrammarCatalog
from app.models.user_grammar_question import UserGrammarQuestion
from app.models.user_grammar_read_event import UserGrammarReadEvent
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_notification import UserNotification
from app.models.user_theory_card import UserTheoryCard
from app.models.user_topic import UserTopic
from app.models.user_user import UserUser

__all__ = [
    'CEFRLevel',
    'TopicVisibility',
    'LemmaEntryKind',
    'LemmaGender',
    'Topic',
    'Concept',
    'ConceptImage',
    'Language',
    'Lemma',
    'LemmaWord',
    'LemmaAudio',
    'ExampleAudio',
    'LemmaVersion',
    'Script',
    'LanguageScript',
    'LemmaScript',
    'GrammarArticle',
    'GrammarBreakdown',
    'GrammarCatalog',
    'GrammarCatalogLemma',
    'GrammarQuestion',
    'User',
    'UserLemmaScript',
    'Exercise',
    'Lesson',
    'UserTopic',
    'ConceptTopic',
    'ConceptCreationLog',
    'FlashcardExport',
    'FlashcardExportLog',
    'AiImageCaptionUsageLog',
    'UserNotification',
    'UserDeviceToken',
    'Trophy',
    'Subscription',
    'ContentReport',
    'UserGrammar',
    'UserGrammarCatalog',
    'UserGrammarQuestion',
    'UserGrammarReadEvent',
    'UserUser',
    'TheoryCard',
    'TheoryQuestion',
    'UserTheoryCard',
    'UserCourse',
    'CourseCatalogFailure',
    'CardSetupState',
    'ShopProduct',
    'ShopOrder',
    'ShopOrderItem',
    'ShopWaitlist',
]

# The shared modules' tables, on the same metadata for create_all (tests) and Alembic: the admin
# settings (lfd-config), scheduled-job history and settings and admin prefill logs (lfd-jobs).
from lfd_config import config_tables  # noqa: E402
from lfd_jobs.logs import job_logs_table  # noqa: E402
from lfd_jobs.runlog import runs_table  # noqa: E402
from lfd_jobs.settings import cron_settings_table  # noqa: E402
from sqlmodel import SQLModel  # noqa: E402

config_tables(SQLModel.metadata)
runs_table(SQLModel.metadata)
cron_settings_table(SQLModel.metadata)
job_logs_table(SQLModel.metadata)
