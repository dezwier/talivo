"""The grammar_breakdown_prefill job is lemma_breakdown_prefill: its Ops settings and run history
move with it, so a changed setting stays and the renamed job is not due again at once.

Revision ID: 203_lemma_breakdown_prefill
Revises: 202_shop_order_items
"""

from alembic import op

revision = "203_lemma_breakdown_prefill"
down_revision = "202_shop_order_items"
branch_labels = None
depends_on = None

OLD, NEW = "grammar_breakdown_prefill", "lemma_breakdown_prefill"


def _rename(old: str, new: str) -> None:
    op.execute(f"UPDATE lfd_cron_settings SET job_id = '{new}' WHERE job_id = '{old}'")
    op.execute(f"UPDATE lfd_job_runs SET job_id = '{new}' WHERE job_id = '{old}'")


def upgrade() -> None:
    _rename(OLD, NEW)


def downgrade() -> None:
    _rename(NEW, OLD)
