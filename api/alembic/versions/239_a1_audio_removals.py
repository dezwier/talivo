"""Audio check of the Japanese and Lithuanian A1 cards (.claude/skills/lemma-quality-control):
every existing clip was listened to by a speech recogniser. The 37 clips that do not clearly say
the word on their card (the Japanese 好き card said 好む) are removed; the app makes each again
from the text now shown, on first play. The list is app/data/audio_removals/a1_2026_12_26.csv.

Revision ID: 239_a1_audio_removals
Revises: 238_lt_a1_pack_order
"""

from alembic import op

revision = "239_a1_audio_removals"
down_revision = "238_lt_a1_pack_order"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.audio_removal import remove_clips
    from app.services.pack_order_load import read_csv

    removed = remove_clips(bind, read_csv("audio_removals/a1_2026_12_26.csv"))
    print(f"239: {removed} lemmas lost a clip that did not match their word")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the clips are made again on first play
