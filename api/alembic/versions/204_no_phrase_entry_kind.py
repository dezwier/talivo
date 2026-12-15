"""A lemma is a word or a sentence: the phrase kind goes. Old phrase lemmas take the kind generation
gives today, word when their concept has a word_type and sentence otherwise, and their stored AI
versions (lemma_version.content) follow.

Revision ID: 204_no_phrase_entry_kind
Revises: 203_lemma_breakdown_prefill
"""

from alembic import op

revision = "204_no_phrase_entry_kind"
down_revision = "203_lemma_breakdown_prefill"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        UPDATE lemma SET entry_kind = CASE
            WHEN EXISTS (
                SELECT 1 FROM concept c
                WHERE c.id = lemma.concept_id AND NULLIF(TRIM(c.word_type), '') IS NOT NULL
            ) THEN 'word'
            ELSE 'sentence'
        END
        WHERE entry_kind = 'phrase'
        """
    )
    op.execute(
        """
        UPDATE lemma_version v
        SET content = jsonb_set(v.content::jsonb, '{entry_kind}', to_jsonb(l.entry_kind::text))::text
        FROM lemma l
        WHERE l.id = v.lemma_id AND v.content ~ '"entry_kind":\\s*"phrase"'
        """
    )


def downgrade() -> None:
    # Which lemmas were phrases is not kept; they stay word or sentence.
    pass
