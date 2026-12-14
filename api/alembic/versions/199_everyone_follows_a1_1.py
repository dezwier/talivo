"""Everyone but the admins follows one vocab pack: A1.1.

One-off, asked for after the packs went from 200 to 100 cards (198), which left every
follower of an old pack with two. Each account that is not an admin follows ``A1.1 Vocab``
and no other pack (``A1.2 Vocab`` ... ``C2.2 Vocab``); they add the next packs themselves.
Decks that are not packs (their own, sentence decks, shared ones) are left alone, and so
are likes. Admin accounts keep what they follow.

No downgrade: what each account followed before is not kept.

Revision ID: 199_everyone_follows_a1_1
Revises: 198_vocab_packs_of_100
"""

import re

import sqlalchemy as sa

from alembic import op

revision = "199_everyone_follows_a1_1"
down_revision = "198_vocab_packs_of_100"
branch_labels = None
depends_on = None

_PACK_NAME = re.compile(r"^(A1|A2|B1|B2|C1|C2)\.(\d+)\s+Vocab$", re.IGNORECASE)
_FIRST = ("A1", 1)


def follow_only_the_first_pack(bind) -> None:
    rows = bind.execute(
        sa.text("SELECT id, name FROM topic WHERE visibility = 'public' AND word_type = 'words' ORDER BY id")
    ).all()
    first = None
    others: list[int] = []
    for topic_id, name in rows:
        match = _PACK_NAME.match((name or "").strip())
        if not match:
            continue
        if (match.group(1).upper(), int(match.group(2))) == _FIRST and first is None:
            first = int(topic_id)
        else:
            others.append(int(topic_id))
    if first is None:
        return  # no packs here (a fresh database)
    not_admin = 'user_id IN (SELECT id FROM "user" WHERE is_admin IS NOT TRUE)'
    if others:
        bind.execute(
            sa.text(
                f"UPDATE user_topic SET subscribed = false WHERE subscribed AND {not_admin} AND topic_id IN :others"
            ).bindparams(sa.bindparam("others", expanding=True)),
            {"others": others},
        )
    bind.execute(
        sa.text(f"UPDATE user_topic SET subscribed = true WHERE NOT subscribed AND {not_admin} AND topic_id = :first"),
        {"first": first},
    )
    bind.execute(
        sa.text(
            """
            INSERT INTO user_topic (user_id, topic_id, owner, liked, subscribed, shared, share_status)
            SELECT u.id, :first, false, false, true, false, 'none' FROM "user" u
            WHERE u.is_admin IS NOT TRUE
              AND NOT EXISTS (SELECT 1 FROM user_topic ut WHERE ut.user_id = u.id AND ut.topic_id = :first)
            """
        ),
        {"first": first},
    )


def upgrade() -> None:
    follow_only_the_first_pack(op.get_bind())


def downgrade() -> None:
    pass
