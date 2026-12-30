"""English-Lithuanian theory questions that leaned on their card ("in this pattern", "this plural",
or an ending asked without its verb) name what they ask about: a quiz shows one question between
those of other cards, with its card out of sight. 30 prompts, some with their explanation
(app/data/theory_question_corrections/en_lt.csv).

Revision ID: 251_standalone_theory_questions
Revises: 250_sentences_without_final_stop
"""

from alembic import op

revision = "251_standalone_theory_questions"
down_revision = "250_sentences_without_final_stop"
branch_labels = None
depends_on = None


def load(bind) -> int:
    from app.services.course_service.question_corrections import apply_corrections
    from app.services.pack_order_load import read_csv

    changed, notes = apply_corrections(bind, "en", "lt", read_csv("theory_question_corrections/en_lt.csv"))
    print(f"251: {changed} theory questions reworded")
    for note in notes:
        print(f"251: {note}")
    return changed


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the questions keep their new wording
