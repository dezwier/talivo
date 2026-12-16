"""example_audio: the clips of theory card examples, one per language and sentence.

The app plays a theory card's examples (POST /course/cards/{id}/examples/{index}/audio). Each
clip is made once per language and spoken sentence and indexed here like lemma_audio
(app/services/course_service/example_audio.py): the MP3 is in R2 when object storage is on,
else on the assets volume, at /assets/audio/examples/{language_code}/{text_key}.mp3. No
backfill: clips are made on first play.

Revision ID: 210_example_audio
Revises: 209_theory_practiced_at
"""

import sqlalchemy as sa

from alembic import op

revision = "210_example_audio"
down_revision = "209_theory_practiced_at"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "example_audio",
        sa.Column("language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("text_key", sa.String(length=16), nullable=False),
        sa.Column("asset_path", sa.String(length=255), nullable=False),
        sa.Column("mtime", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.PrimaryKeyConstraint("language_code", "text_key"),
    )


def downgrade() -> None:
    op.drop_table("example_audio")
