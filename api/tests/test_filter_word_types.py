"""POS word_types filter on concept queries."""

import uuid

from sqlmodel import Session

from app.core.database import engine
from app.models.models import Concept
from app.schemas.filter import FilterConfig
from app.services.filter_service.parsing import parse_word_types
from app.services.filter_service.queries import build_filtered_query


def test_parse_word_types_none_and_subset():
    assert parse_word_types(None) is None
    assert parse_word_types("") is None
    assert parse_word_types("noun,verb") == ["noun", "verb"]
    assert parse_word_types(" Noun , VERB ") == ["noun", "verb"]


def test_word_types_subset_excludes_other_pos(test_user):
    user, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    noun_term = f"noun_{suffix}"
    verb_term = f"verb_{suffix}"
    blank_term = f"blank_{suffix}"

    with Session(engine) as session:
        session.add(Concept(user_id=user.id, term=noun_term, word_type="noun"))
        session.add(Concept(user_id=user.id, term=verb_term, word_type="Verb"))
        session.add(Concept(user_id=user.id, term=blank_term, word_type=None))
        session.commit()

        base = dict(user_id=user.id, only_own_concepts=True)
        all_on = {
            row.term
            for row in session.exec(build_filtered_query(FilterConfig(**base))).all()
        }
        nouns = {
            row.term
            for row in session.exec(
                build_filtered_query(FilterConfig(**base, word_types="noun"))
            ).all()
        }

        assert noun_term in all_on
        assert verb_term in all_on
        assert blank_term in all_on
        assert nouns == {noun_term}
