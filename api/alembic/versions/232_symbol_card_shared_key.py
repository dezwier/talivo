"""A symbol card is kept by what the symbol is (script, deck, character, sound), so the same
letter with the same sound in another language is the same card. Cards get their shared key from
the content files; where a user had the same symbol in two languages, the furthest card stays and
the exercises of the others move to it."""

import sqlalchemy as sa

from alembic import op
from app.services.symbol_service.content import shared_key

revision = "232_symbol_card_shared_key"
down_revision = "231_respell_romanization"
branch_labels = None
depends_on = None


def backfill(bind) -> int:
    """Give every card its shared key, merging a user's cards of the same symbol; how many merged."""
    rows = bind.execute(sa.text(
        "SELECT id, user_id, language_code, symbol_key, leitner_bin FROM user_symbol_card "
        "WHERE shared_key IS NULL ORDER BY leitner_bin DESC, id"
    )).fetchall()
    kept: dict[tuple[int, str], int] = {
        (user_id, shared): card_id for card_id, user_id, shared in bind.execute(sa.text(
            "SELECT id, user_id, shared_key FROM user_symbol_card WHERE shared_key IS NOT NULL"
        )).fetchall()
    }
    merged = 0
    for card_id, user_id, language, key, _bin in rows:
        shared = shared_key(language, key)
        if shared is None:
            continue
        keeper = kept.get((user_id, shared))
        if keeper is None:
            kept[(user_id, shared)] = card_id
            bind.execute(sa.text("UPDATE user_symbol_card SET shared_key = :s WHERE id = :id"), {"s": shared, "id": card_id})
            continue
        bind.execute(
            sa.text("UPDATE exercise SET user_symbol_card_id = :keep WHERE user_symbol_card_id = :gone"),
            {"keep": keeper, "gone": card_id},
        )
        bind.execute(sa.text("DELETE FROM user_symbol_card WHERE id = :id"), {"id": card_id})
        merged += 1
    return merged


def upgrade() -> None:
    op.add_column("user_symbol_card", sa.Column("shared_key", sa.String(length=200), nullable=True))
    op.create_index("ix_user_symbol_card_shared_key", "user_symbol_card", ["shared_key"])
    backfill(op.get_bind())
    op.create_unique_constraint("uq_user_symbol_card_shared", "user_symbol_card", ["user_id", "shared_key"])


def downgrade() -> None:
    op.drop_constraint("uq_user_symbol_card_shared", "user_symbol_card", type_="unique")
    op.drop_index("ix_user_symbol_card_shared_key", table_name="user_symbol_card")
    op.drop_column("user_symbol_card", "shared_key")
