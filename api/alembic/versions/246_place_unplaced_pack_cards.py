"""Every vocab pack holds 100 cards again in the shared order. "Good morning" was added to
A1.1 by hand, without a position, which made A1.1 101 cards while A1.3 had one position free
(36): it takes that position. Any other card added to a pack that way gets a free position of
its level too. The languages with an order of their own (lt, jp, it) already had 100 a pack.

Revision ID: 246_place_unplaced_pack_cards
Revises: 245_it_a1_missing_example
"""

from alembic import op

revision = "246_place_unplaced_pack_cards"
down_revision = "245_it_a1_missing_example"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.concept_merge import place_unplaced_cards

    print(f"246: {place_unplaced_cards(bind)} cards got a position")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the card keeps its position
