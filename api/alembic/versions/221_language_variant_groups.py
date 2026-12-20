"""languages.variant_group: regional variants of one language, which never pair with each other.

Two languages of the same group cannot be a user's native and learning language, and no job
makes cards, catalogs or breakdowns for them (app/services/language_variants.py). A language
always blocks pairing with itself, group or not. The groups:

- english: en (British), us (American)
- portuguese: pt (Portugal), br (Brazil)
- dutch: nd (Netherlands), nl (Flemish)
- spanish: es (Spain), xl (Latin America)

Users already on such a pair (or on the same language twice) lose their learning language, so
the app asks them for one again (its language step shows while the learning language is empty).

The downgrade drops the column; the cleared learning languages stay cleared.

Revision ID: 221_language_variant_groups
Revises: 220_theory_card_repetition
"""

import sqlalchemy as sa

from alembic import op

revision = "221_language_variant_groups"
down_revision = "220_theory_card_repetition"
branch_labels = None
depends_on = None

GROUPS = {
    "english": ("en", "us"),
    "portuguese": ("pt", "br"),
    "dutch": ("nd", "nl"),
    "spanish": ("es", "xl"),
}


def upgrade() -> None:
    op.add_column("languages", sa.Column("variant_group", sa.String(length=16), nullable=True))
    conn = op.get_bind()
    for group, codes in GROUPS.items():
        conn.execute(
            sa.text("UPDATE languages SET variant_group = :group WHERE code = ANY(:codes)"),
            {"group": group, "codes": list(codes)},
        )
    conn.execute(
        sa.text(
            """
            UPDATE "user" u SET lang_learning = ''
            WHERE COALESCE(TRIM(u.lang_learning), '') <> ''
              AND (
                LOWER(TRIM(u.lang_native)) = LOWER(TRIM(u.lang_learning))
                OR EXISTS (
                  SELECT 1 FROM languages n JOIN languages l
                    ON n.variant_group IS NOT NULL AND n.variant_group = l.variant_group
                  WHERE n.code = LOWER(TRIM(u.lang_native))
                    AND l.code = LOWER(TRIM(u.lang_learning))
                )
              )
            """
        )
    )


def downgrade() -> None:
    op.drop_column("languages", "variant_group")
