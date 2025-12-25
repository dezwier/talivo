"""Fix lemma uniqueness trigger to use concept_topic junction table

Revision ID: 042_fix_lemma_uniqueness_trigger
Revises: 041_create_concept_topic
Create Date: 2025-12-25 21:40:00.000000

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '042_fix_lemma_uniqueness_trigger'
down_revision = '041_create_concept_topic'
branch_labels = None
depends_on = None


def upgrade() -> None:
    """Update trigger function to use concept_topic junction table instead of topic_id column."""
    connection = op.get_bind()
    
    # Update the function to check for topics via concept_topic junction table
    connection.execute(
        sa.text("""
            CREATE OR REPLACE FUNCTION check_lemma_uniqueness_for_topics()
            RETURNS TRIGGER AS $$
            BEGIN
                -- Check if the concept has any topics via concept_topic junction table
                IF EXISTS (
                    SELECT 1 FROM concept_topic WHERE concept_id = NEW.concept_id
                ) THEN
                    -- Check if there's already another lemma with the same concept_id and language_code
                    IF EXISTS (
                        SELECT 1 FROM lemma
                        WHERE concept_id = NEW.concept_id
                        AND language_code = NEW.language_code
                        AND id != NEW.id
                    ) THEN
                        RAISE EXCEPTION 'Only one lemma per language is allowed for concepts with topics. Concept ID: %, Language: %', NEW.concept_id, NEW.language_code;
                    END IF;
                END IF;
                RETURN NEW;
            END;
            $$ LANGUAGE plpgsql;
        """)
    )


def downgrade() -> None:
    """Revert trigger function to use topic_id column (for migration rollback)."""
    connection = op.get_bind()
    
    # Revert to the old version that checks topic_id column
    # Note: This will only work if topic_id column exists (i.e., if migration 041 is rolled back)
    connection.execute(
        sa.text("""
            CREATE OR REPLACE FUNCTION check_lemma_uniqueness_for_topics()
            RETURNS TRIGGER AS $$
            BEGIN
                -- Check if the concept has a topic_id
                IF EXISTS (
                    SELECT 1 FROM concept WHERE id = NEW.concept_id AND topic_id IS NOT NULL
                ) THEN
                    -- Check if there's already another lemma with the same concept_id and language_code
                    IF EXISTS (
                        SELECT 1 FROM lemma
                        WHERE concept_id = NEW.concept_id
                        AND language_code = NEW.language_code
                        AND id != NEW.id
                    ) THEN
                        RAISE EXCEPTION 'Only one lemma per language is allowed for concepts with topic_id. Concept ID: %, Language: %', NEW.concept_id, NEW.language_code;
                    END IF;
                END IF;
                RETURN NEW;
            END;
            $$ LANGUAGE plpgsql;
        """)
    )

