"""Answer streaks: how many answers in a row a user got right, across lessons and across symbols,
words and rules. The user row keeps the run they are on and their longest; both are filled from
the exercises recorded so far.

Revision ID: 234_answer_streak
Revises: 233_trophy_subject
"""

import sqlalchemy as sa

from alembic import op

revision = "234_answer_streak"
down_revision = "233_trophy_subject"
branch_labels = None
depends_on = None

# Every answer in the order given, numbered by how many wrong ones came before it: the right
# answers between two wrong ones share a number, and that group's size is a run.
_RUNS = """
WITH answers AS (
    SELECT l.user_id AS user_id,
           CASE WHEN e.result = 'success' THEN 1 ELSE 0 END AS ok,
           SUM(CASE WHEN e.result = 'success' THEN 0 ELSE 1 END)
               OVER (PARTITION BY l.user_id ORDER BY e.end_time, e.id) AS run
    FROM exercise e JOIN lesson l ON l.id = e.lesson_id
    WHERE e.exercise_type NOT LIKE '%discovery%' AND e.exercise_type NOT LIKE '%summary%'
),
runs AS (SELECT user_id, run, SUM(ok) AS length FROM answers GROUP BY user_id, run)
SELECT r.user_id,
       MAX(r.length) AS best,
       MAX(CASE WHEN r.run = last.run THEN r.length ELSE 0 END) AS current
FROM runs r JOIN (SELECT user_id, MAX(run) AS run FROM runs GROUP BY user_id) last ON last.user_id = r.user_id
GROUP BY r.user_id
"""


def backfill(bind) -> int:
    """Set every user's streaks from their recorded exercises; how many users had any."""
    rows = bind.execute(sa.text(_RUNS)).fetchall()
    for user_id, best, current in rows:
        bind.execute(
            sa.text('UPDATE "user" SET answer_streak = :current, answer_streak_best = :best WHERE id = :id'),
            {"current": int(current or 0), "best": int(best or 0), "id": user_id},
        )
    return len(rows)


def upgrade() -> None:
    op.add_column("user", sa.Column("answer_streak", sa.Integer(), nullable=False, server_default="0"))
    op.add_column("user", sa.Column("answer_streak_best", sa.Integer(), nullable=False, server_default="0"))
    backfill(op.get_bind())


def downgrade() -> None:
    op.drop_column("user", "answer_streak_best")
    op.drop_column("user", "answer_streak")
