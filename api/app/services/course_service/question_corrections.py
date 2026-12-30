"""
Reworded theory questions: a prompt (and its explanation) that could not stand alone in a quiz.

``app/data/theory_question_corrections/<native>_<learning>.csv`` names each question by its card's
generation and name and its slug, with the prompt it had; a question whose prompt is no longer that
one (the card was made again, or it was corrected already) is left as it is.
"""
import json

import sqlalchemy as sa

from app.services.course_service.printable import is_printable


def apply_corrections(bind, native: str, learning: str, rows: list[dict[str, str]]) -> tuple[int, list[str]]:
    """Reword the pair's live questions the rows name. Returns (questions changed, notes on the rest)."""
    changed = 0
    notes: list[str] = []
    for row in rows:
        where = f"{row['card']} / {row['slug']} (generation {row['generation']})"
        found = bind.execute(
            sa.text(
                "SELECT q.id, q.type, q.prompt, q.payload FROM theory_question q "
                "JOIN theory_card c ON c.id = q.theory_card_id "
                "WHERE c.native_language_code = :native AND c.learning_language_code = :learning "
                "AND c.generation = :generation AND c.name = :card AND q.slug = :slug AND q.retired_at IS NULL"
            ),
            {"native": native, "learning": learning, "generation": int(row["generation"]),
             "card": row["card"], "slug": row["slug"]},
        ).fetchall()
        if not found:
            notes.append(f"{where}: no live question")
            continue
        for qid, qtype, prompt, payload in found:
            if prompt == row["prompt"]:
                continue  # corrected already
            if prompt != row["old_prompt"]:
                notes.append(f"{where}: another prompt now, left as it is")
                continue
            fields = json.loads(payload) if isinstance(payload, str) else dict(payload or {})
            printable = is_printable({"prompt": row["prompt"], "type": qtype, **fields})
            bind.execute(
                sa.text(
                    "UPDATE theory_question SET prompt = :prompt, explain = COALESCE(:explain, explain), "
                    "printable = :printable WHERE id = :id"
                ),
                {"prompt": row["prompt"], "explain": row["explain"] or None, "printable": printable, "id": qid},
            )
            changed += 1
    return changed, notes
