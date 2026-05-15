"""Shared fixtures for lessons tests."""
import json
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select
from datetime import datetime, timedelta

from app.core.database import engine
from app.models.models import (
    Concept,
    ConceptTopic,
    Exercise,
    GrammarBreakdown,
    Language,
    Lemma,
    LemmaScript,
    LanguageScript,
    Script,
    Topic,
    User,
    UserLemmaScript,
    Lesson,
    UserTopic,
)
from app.models.enums import TopicShareStatus, TopicVisibility

FILTER_CONFIG = {
    "user_id": None,
    "visible_languages": "en",
    "topic_ids": None,
    "include_without_topic": True,
    "has_images": None,
    "has_audio": None,
    "is_complete": None,
    "search": None,
    "leitner_bins": None,
    "learning_status": None,
    "only_own_concepts": None,
}

