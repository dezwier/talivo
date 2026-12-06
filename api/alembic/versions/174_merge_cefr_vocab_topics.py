"""Merge per-POS public Vocab CEFR topics into one topic per band.

Revision ID: 174_merge_cefr_topics
Revises: 173_user_skill_xp
Create Date: 2026-09-10
"""

from sqlmodel import Session

from alembic import op

revision = "174_merge_cefr_topics"
down_revision = "173_user_skill_xp"
branch_labels = None
depends_on = None


def upgrade() -> None:
    from app.services.topic_service.cefr_vocab_merge import merge_cefr_pos_topics

    bind = op.get_bind()
    with Session(bind) as session:
        merge_cefr_pos_topics(session)
        session.commit()


def downgrade() -> None:
    # Irreversible data merge; POS is retained on concept.word_type.
    pass
