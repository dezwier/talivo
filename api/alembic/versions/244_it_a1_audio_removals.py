"""Audio check of the Italian A1 cards: 346 existing clips were listened to by a speech
recogniser. Two do not say the word on their card (Denaro said "soldi", Nonno said "nonna") and
are removed; the app makes each again from the text shown, on first play.

Revision ID: 244_it_a1_audio_removals
Revises: 243_it_a1_corrections_and_order
"""

from alembic import op

revision = "244_it_a1_audio_removals"
down_revision = "243_it_a1_corrections_and_order"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.audio_removal import remove_clips
    from app.services.pack_order_load import read_csv

    removed = remove_clips(bind, read_csv("audio_removals/it_a1_2026_12_26.csv"))
    print(f"244: {removed} lemmas lost a clip that did not match their word")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the clips are made again on first play
