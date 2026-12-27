"""Three A1 cards go back to their place in the shared order. Saving a card from the app's edit
sheet sent back the pack its learning language shows it in, and the API took that for a move:
on 2026-12-27 cat, slowly and short left their packs for A1.5 (their Lithuanian pack), without
a position or group, which made A1.5 103 cards and A1.1, A1.6 and A1.10 99. Each returns to the
position it left, still free. The save itself no longer moves a card (keep_stored_packs).

A card that is no longer in a pack without a position, or whose position is taken, is left as
it is. The languages with an order of their own (lt, jp, it) never saw the move.

Revision ID: 247_cards_back_in_their_packs
Revises: 246_place_unplaced_pack_cards
"""

import sqlalchemy as sa

from alembic import op

revision = "247_cards_back_in_their_packs"
down_revision = "246_place_unplaced_pack_cards"
branch_labels = None
depends_on = None

# (card, its pack, its position there, its group)
BACK = [
    (50709, "A1.1 Vocab", 91, "animals and things"),  # cat
    (53183, "A1.6 Vocab", 21, "direction and movement"),  # slowly
    (53155, "A1.10 Vocab", 9, "time words 2/2"),  # short (lasting a small amount of time)
]


def load(bind) -> int:
    """Returns how many cards went back."""
    back = 0
    for concept_id, pack, position, group in BACK:
        target = bind.execute(
            sa.text("SELECT id FROM topic WHERE name = :name AND visibility = 'public' AND word_type = 'words'"),
            {"name": pack},
        ).scalar()
        if target is None:
            continue
        stray = bind.execute(
            sa.text(
                "SELECT ct.topic_id FROM concept_topic ct JOIN topic t ON t.id = ct.topic_id "
                "WHERE ct.concept_id = :concept AND ct.position IS NULL AND t.visibility = 'public' "
                "AND t.word_type = 'words' AND t.name LIKE 'A1.%'"
            ),
            {"concept": concept_id},
        ).scalar()
        taken = bind.execute(
            sa.text("SELECT 1 FROM concept_topic WHERE topic_id = :topic AND position = :position"),
            {"topic": target, "position": position},
        ).first()
        if stray is None or taken is not None:
            continue
        bind.execute(
            sa.text(
                "UPDATE concept_topic SET topic_id = :target, position = :position, group_name = :group "
                "WHERE concept_id = :concept AND topic_id = :stray"
            ),
            {"target": target, "position": position, "group": group, "concept": concept_id, "stray": stray},
        )
        back += 1
    return back


def upgrade() -> None:
    print(f"247: {load(op.get_bind())} cards back in their packs")


def downgrade() -> None:
    pass  # the cards stay where they belong
