"""Add Esperanto language and latin language_script row.

Revision ID: 133_add_esperanto
Revises: 132_script_show_in_app
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "133_add_esperanto"
down_revision = "132_script_show_in_app"
branch_labels = None
depends_on = None


def upgrade() -> None:
    languages_table = sa.table(
        "languages",
        sa.column("code", sa.String),
        sa.column("name", sa.String),
    )
    op.bulk_insert(
        languages_table,
        [{"code": "eo", "name": "Esperanto"}],
    )

    op.execute(
        """
        INSERT INTO language_script (
            language_code, script_id, is_default, is_pronunciation, learning_order
        )
        SELECT 'eo', s.id, TRUE, TRUE, 1
        FROM script AS s
        WHERE s.code = 'latin'
        """
    )


def downgrade() -> None:
    op.execute("DELETE FROM language_script WHERE language_code = 'eo'")
    op.execute("DELETE FROM languages WHERE code = 'eo'")
