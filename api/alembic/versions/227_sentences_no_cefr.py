"""A CEFR level is for words: a card without a word type, of a sentences pack and in no vocab
pack, has none."""

from alembic import op

revision = "227_sentences_no_cefr"
down_revision = "226_prompt_versions"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        UPDATE concept SET cefr = NULL
        WHERE cefr IS NOT NULL
          AND coalesce(trim(word_type), '') = ''
          AND EXISTS (
            SELECT 1 FROM concept_topic ct JOIN topic t ON t.id = ct.topic_id
            WHERE ct.concept_id = concept.id AND lower(t.word_type::text) = 'sentences'
          )
          AND NOT EXISTS (
            SELECT 1 FROM concept_topic ct JOIN topic t ON t.id = ct.topic_id
            WHERE ct.concept_id = concept.id
              AND (t.name ~* '^(A1|A2|B1|B2|C1|C2)(\\.[0-9]+)?\\s+Vocab$' OR t.name ~* '^Vocab\\s+(A1|A2|B1|B2|C1|C2)\\s+-')
          )
        """
    )


def downgrade() -> None:
    pass  # the levels cleared are not kept
