"""Sentence cards do not end in a full stop: about two thirds of the public sentences did (Dutch,
Lithuanian, ...), the others did not. The final full stop of every text of every sentence card is
taken off, in each script and in each model version; a question mark, an exclamation mark and an
ellipsis stay. Each clip moves with its text, so none is made again
(app/services/sentence_final_stops.py). New sentences are stored without it.

Revision ID: 250_sentences_without_final_stop
Revises: 249_follow_history_in_phrases
"""

from alembic import op

revision = "250_sentences_without_final_stop"
down_revision = "249_follow_history_in_phrases"
branch_labels = None
depends_on = None


def upgrade() -> None:
    from app.services.sentence_final_stops import strip_final_stops

    texts, versions, clips = strip_final_stops(op.get_bind())
    print(f"250: final full stop taken off {texts} sentence texts and {versions} model versions; {clips} clips kept")


def downgrade() -> None:
    pass  # the sentences stay without their full stop
