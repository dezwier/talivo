"""Backfill missing user_grammar_read_event rows from total_read_seconds.

Revision ID: 170_grammar_read_reconcile
Revises: 169_ugq_liked
Create Date: 2026-08-27
"""

from sqlmodel import Session

from alembic import op

revision = "170_grammar_read_reconcile"
down_revision = "169_ugq_liked"
branch_labels = None
depends_on = None


def upgrade() -> None:
    from app.services.user_grammar_service import reconcile_grammar_read_events

    session = Session(bind=op.get_bind())
    reconcile_grammar_read_events(session)
    session.flush()


def downgrade() -> None:
    # Irreversible data backfill.
    pass
