"""The content jobs are named for what they make: vocab_image, vocab_lemma, vocab_breakdown,
theory_catalog and theory_card (were image_prefill, lemma_prefill, lemma_breakdown_prefill,
course_catalog and theory_cards). Their Ops settings and run history move with them, so a changed
setting stays and a renamed job is not due again at once; the admin's runs of them too.

The model calls they make are recorded under the same names (the AI costs chart): concept_image,
lemma, grammar_breakdown and course_catalog become vocab_image, vocab_lemma, vocab_breakdown and
theory_catalog, their past calls included.

Revision ID: 215_vocab_theory_job_names
Revises: 214_essential_first_words
"""

from alembic import op

revision = "215_vocab_theory_job_names"
down_revision = "214_essential_first_words"
branch_labels = None
depends_on = None

JOBS = {
    "image_prefill": "vocab_image",
    "lemma_prefill": "vocab_lemma",
    "lemma_breakdown_prefill": "vocab_breakdown",
    "course_catalog": "theory_catalog",
    "theory_cards": "theory_card",
}
FEATURES = {
    "concept_image": "vocab_image",
    "lemma": "vocab_lemma",
    "grammar_breakdown": "vocab_breakdown",
    "course_catalog": "theory_catalog",
}


def _rename_job(old: str, new: str) -> None:
    op.execute(f"UPDATE lfd_cron_settings SET job_id = '{new}' WHERE job_id = '{old}'")
    op.execute(f"UPDATE lfd_job_runs SET job_id = '{new}' WHERE job_id = '{old}'")
    if op.get_bind().dialect.name == "postgresql":
        op.execute(
            f"UPDATE lfd_jobs SET payload = jsonb_set(payload::jsonb, '{{job_type}}', '\"{new}\"')::json, "
            f"subject = 'admin_prefill:{new}', "
            f"dedupe_key = CASE WHEN dedupe_key IS NULL THEN NULL ELSE 'admin_prefill:{new}' END "
            f"WHERE kind = 'admin_prefill' AND payload->>'job_type' = '{old}'"
        )


def _rename_feature(old: str, new: str) -> None:
    op.execute(f"UPDATE lfd_llm_usage SET feature = '{new}' WHERE feature = '{old}'")


def upgrade() -> None:
    _rename_job("grammar_breakdown_prefill", "vocab_breakdown")  # admin runs from before 203
    for old, new in JOBS.items():
        _rename_job(old, new)
    for old, new in FEATURES.items():
        _rename_feature(old, new)


def downgrade() -> None:
    for old, new in JOBS.items():
        _rename_job(new, old)
    for old, new in FEATURES.items():
        _rename_feature(new, old)
