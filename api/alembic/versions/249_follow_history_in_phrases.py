"""Every user follows the public History deck in Phrases, and no other public sentences deck:
Phrases starts for everyone with that one deck. Follows of other public sentences decks are
dropped; a user's own decks, decks shared with them and every words deck are left as they are.
Without a public sentences deck named History nothing changes. New users follow it at sign-up
(app/services/topic_service/default_subscriptions.py).

Revision ID: 249_follow_history_in_phrases
Revises: 248_concept_kind
"""

import sqlalchemy as sa

from alembic import op

revision = "249_follow_history_in_phrases"
down_revision = "248_concept_kind"
branch_labels = None
depends_on = None

# A deck without a kind is a sentences deck.
_PUBLIC_SENTENCES = "topic.visibility = 'public' AND COALESCE(topic.word_type, 'sentences') <> 'words'"
_IS_HISTORY = "LOWER(TRIM(topic.name)) = 'history'"

_HISTORY_IDS = sa.text(f"SELECT topic.id FROM topic WHERE {_PUBLIC_SENTENCES} AND {_IS_HISTORY}")

_UNFOLLOW_OTHERS = sa.text(
    f"""
    UPDATE user_topic SET subscribed = false
    WHERE subscribed = true AND owner = false AND shared = false
      AND topic_id IN (SELECT topic.id FROM topic WHERE {_PUBLIC_SENTENCES} AND NOT ({_IS_HISTORY}))
    """
)

_FOLLOW_AGAIN = sa.text(
    f"""
    UPDATE user_topic SET subscribed = true
    WHERE subscribed = false AND owner = false
      AND topic_id IN (SELECT topic.id FROM topic WHERE {_PUBLIC_SENTENCES} AND {_IS_HISTORY})
    """
)

_FOLLOW_NEW = sa.text(
    f"""
    INSERT INTO user_topic (user_id, topic_id, owner, liked, subscribed, shared, share_status)
    SELECT "user".id, topic.id, false, false, true, false, 'none'
    FROM "user" CROSS JOIN topic
    WHERE {_PUBLIC_SENTENCES} AND {_IS_HISTORY}
      AND NOT EXISTS (
        SELECT 1 FROM user_topic
        WHERE user_topic.user_id = "user".id AND user_topic.topic_id = topic.id
      )
    """
)


def follow_history_only(bind) -> int:
    """Makes History the one public sentences deck everyone follows; how many History decks
    there are (0: nothing was changed)."""
    history = bind.execute(_HISTORY_IDS).fetchall()
    if not history:
        return 0
    bind.execute(_UNFOLLOW_OTHERS)
    bind.execute(_FOLLOW_AGAIN)
    bind.execute(_FOLLOW_NEW)
    return len(history)


def upgrade() -> None:
    follow_history_only(op.get_bind())


def downgrade() -> None:
    # Which decks a user followed before is not kept.
    pass
