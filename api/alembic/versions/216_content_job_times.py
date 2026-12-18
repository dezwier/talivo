"""The content jobs run one after the other from 01:00 UTC: vocab_lemma 01:00, vocab_breakdown 02:00
(was 06:00), theory_catalog 03:00 (was 02:00), theory_card 04:00 (was 03:00).

crons.yaml has the new times; an Ops setting holds its own schedule and wins over it, so the
settings saved for these jobs (vocab_breakdown's says 06:00) move too. Enabled and params stay.

Revision ID: 216_content_job_times
Revises: 215_vocab_theory_job_names
"""

from alembic import op

revision = "216_content_job_times"
down_revision = "215_vocab_theory_job_names"
branch_labels = None
depends_on = None

NEW = {
    "vocab_lemma": "0 1 * * *",
    "vocab_breakdown": "0 2 * * *",
    "theory_catalog": "0 3 * * *",
    "theory_card": "0 4 * * *",
}
OLD = {
    "vocab_lemma": "0 1 * * *",
    "vocab_breakdown": "0 6 * * *",
    "theory_catalog": "0 2 * * *",
    "theory_card": "0 3 * * *",
}


def _set(schedules: dict[str, str]) -> None:
    for job_id, schedule in schedules.items():
        op.execute(f"UPDATE lfd_cron_settings SET schedule = '{schedule}' WHERE job_id = '{job_id}'")


def upgrade() -> None:
    _set(NEW)


def downgrade() -> None:
    _set(OLD)
