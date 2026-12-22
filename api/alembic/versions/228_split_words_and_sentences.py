"""A card is a word (it has a word type) or a sentence (it has none), and a words pack holds
words only. A sentence that was also put in a words pack is split: the sentence stays in its
sentence packs, without a level, and the words pack gets a word card of its own in the same
place (an exclamation: these are greetings). The word card starts without lemmas and image; the
nightly jobs make them. Lemmas and the progress on them stay with the sentence."""

from alembic import op

revision = "228_split_words_and_sentences"
down_revision = "227_sentences_no_cefr"
branch_labels = None
depends_on = None

_MIXED = """
    SELECT c.id FROM concept c
    WHERE coalesce(trim(c.word_type), '') = ''
      AND EXISTS (SELECT 1 FROM concept_topic ct JOIN topic t ON t.id = ct.topic_id
                  WHERE ct.concept_id = c.id AND lower(t.word_type::text) = 'words')
      AND EXISTS (SELECT 1 FROM concept_topic ct JOIN topic t ON t.id = ct.topic_id
                  WHERE ct.concept_id = c.id AND lower(t.word_type::text) = 'sentences')
"""


def upgrade() -> None:
    op.execute(
        f"""
        DO $$
        DECLARE old_id integer; new_id integer;
        BEGIN
          FOR old_id IN {_MIXED} LOOP
            INSERT INTO concept (term, description, example_sentence, attribution, user_id, cefr, word_type, created_at)
            SELECT c.term, c.description, c.example_sentence, c.attribution, c.user_id, c.cefr, 'exclamation', now()
            FROM concept c WHERE c.id = old_id
            RETURNING id INTO new_id;
            UPDATE concept_topic ct SET concept_id = new_id
            FROM topic t
            WHERE ct.concept_id = old_id AND t.id = ct.topic_id AND lower(t.word_type::text) = 'words';
            UPDATE concept SET cefr = NULL WHERE id = old_id;
          END LOOP;
        END $$;
        """
    )


def downgrade() -> None:
    pass  # the split is not undone
