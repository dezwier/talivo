"""Theory cards have no image any more: drop the image columns, the content's ``visual`` (the
scene an image was made from) and the theory_images job's cron setting.

Revision ID: 213_drop_theory_images
Revises: 212_old_course_leftovers
"""

import sqlalchemy as sa

from alembic import op

revision = "213_drop_theory_images"
down_revision = "212_old_course_leftovers"
branch_labels = None
depends_on = None

_COLUMNS = ("image_path", "image_mtime", "image_model", "image_failed_at")


def upgrade() -> None:
    with op.batch_alter_table("theory_card") as batch:
        for column in _COLUMNS:
            batch.drop_column(column)
    if op.get_bind().dialect.name == "postgresql":
        op.execute(
            "UPDATE theory_card SET content = (content::jsonb - 'visual')::json "
            "WHERE content IS NOT NULL AND content::jsonb ? 'visual'"
        )
    op.execute("DELETE FROM lfd_cron_settings WHERE job_id = 'theory_images'")


def downgrade() -> None:
    with op.batch_alter_table("theory_card") as batch:
        batch.add_column(sa.Column("image_path", sa.String(length=255), nullable=True))
        batch.add_column(sa.Column("image_mtime", sa.Integer(), nullable=True))
        batch.add_column(sa.Column("image_model", sa.String(length=64), nullable=True))
        batch.add_column(sa.Column("image_failed_at", sa.DateTime(), nullable=True))
