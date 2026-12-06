"""Add lemma entry kind and lemma_word table.

Revision ID: 119_lemma_entry_kind_word
Revises: 118_drop_lemma_term_column
Create Date: 2026-04-15
"""

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

# pylint: disable=no-member


revision = "119_lemma_entry_kind_word"
down_revision = "118_drop_lemma_term_column"
branch_labels = None
depends_on = None


LEMMA_GENDER_VALUES = (
    "masculine",
    "feminine",
    "neuter",
    "common",
    "uter",
    "animate",
    "inanimate",
    "personal",
    "impersonal",
    "virile",
    "nonvirile",
    "human",
    "nonhuman",
    "other",
)

lemma_gender_enum = postgresql.ENUM(
    *LEMMA_GENDER_VALUES,
    name="lemma_gender",
    create_type=False,
)


def upgrade() -> None:
    op.add_column(
        "lemma",
        sa.Column(
            "entry_kind",
            sa.String(),
            nullable=False,
            server_default="sentence",
        ),
    )
    op.create_check_constraint(
        "ck_lemma_entry_kind_valid",
        "lemma",
        "entry_kind IN ('word', 'phrase', 'sentence')",
    )

    lemma_gender_enum.create(op.get_bind(), checkfirst=True)
    op.create_table(
        "lemma_word",
        sa.Column("lemma_id", sa.Integer(), nullable=False),
        sa.Column("pos", sa.String(), nullable=True),
        sa.Column("gender", lemma_gender_enum, nullable=True),
        sa.Column("article", sa.String(), nullable=True),
        sa.Column("example_sentence", sa.String(), nullable=True),
        sa.ForeignKeyConstraint(["lemma_id"], ["lemma.id"]),
        sa.PrimaryKeyConstraint("lemma_id"),
    )

    # Backfill: default all to sentence.
    op.execute("UPDATE lemma SET entry_kind = 'sentence'")

    # Override to word for lemmas linked to concepts in any topic named 'Basic Objects'
    # (case-insensitive match).
    op.execute(
        """
        UPDATE lemma AS l
        SET entry_kind = 'word'
        WHERE EXISTS (
            SELECT 1
            FROM concept_topic ct
            JOIN topic t ON t.id = ct.topic_id
            WHERE ct.concept_id = l.concept_id
              AND lower(trim(t.name)) = lower('Basic Objects')
        )
        """
    )

    # Keep app-level default semantics only; remove DB default.
    op.alter_column("lemma", "entry_kind", server_default=None)


def downgrade() -> None:
    op.drop_table("lemma_word")
    op.drop_constraint("ck_lemma_entry_kind_valid", "lemma", type_="check")
    op.drop_column("lemma", "entry_kind")
    lemma_gender_enum.drop(op.get_bind(), checkfirst=True)
