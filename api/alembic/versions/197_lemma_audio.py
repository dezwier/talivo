"""Lemma audio keeps one clip per spoken text.

New table lemma_audio (lemma_id, text_key, asset_path, mtime, created_at), one row per lemma
and spoken text (app/services/lemma_service/audio_clips.py). Until now a lemma had one clip,
/assets/audio/{lemma_id}.mp3, stamped in lemma.audio_mtime.

What an existing clip says was never recorded, so it is judged. It is recorded as the clip
of the lemma's current spoken text (its pronunciation script text, else its default script
text) when either holds:

- the lemma has not changed since the clip was made (updated_at null or not later than
  audio_mtime; updated_at moves on every edit and every regeneration), or
- the lemma changed, but its spoken text cannot have: it has versions (lemma_version) and each
  of them has exactly the current text in that script. A newer model that re-made the lemma
  with the same text, or an edit of only the description or IPA, keeps the clip.

Any other clip may say an earlier text: it gets no row, so it is no longer served, and is
made again on first play or by ``python -m app.services.lemma_audio_backfill --apply``.
lemma.audio_mtime is left as it is.

The downgrade drops the table (the clips made since stay in the bucket, unindexed).

Revision ID: 197_lemma_audio
Revises: 196_concept_topic_position
"""

import hashlib
import json

import sqlalchemy as sa

from alembic import op

revision = "197_lemma_audio"
down_revision = "196_concept_topic_position"
branch_labels = None
depends_on = None

_BATCH = 5000


def _text_key(text: str) -> str:
    """Same as audio_clips.text_key."""
    return hashlib.sha1((text or "").strip().encode("utf-8")).hexdigest()[:16]


def _all_versions_say(versions, script_id, spoken: str) -> bool:
    """True when the lemma has versions and each has exactly ``spoken`` in this script."""
    if not versions:
        return False
    for content in versions:
        try:
            scripts = (json.loads(content or "{}") or {}).get("scripts") or {}
        except (TypeError, ValueError):
            return False
        if str(scripts.get(str(script_id)) or "").strip() != spoken:
            return False
    return True


def upgrade() -> None:
    table = op.create_table(
        "lemma_audio",
        sa.Column(
            "lemma_id",
            sa.Integer(),
            sa.ForeignKey("lemma.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("text_key", sa.String(length=16), primary_key=True),
        sa.Column("asset_path", sa.String(length=255), nullable=False),
        sa.Column("mtime", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
    )
    rows = op.get_bind().execute(
        sa.text(
            """
            SELECT l.id, l.audio_mtime, p.script_id, p.text, d.script_id, d.text,
                   (l.updated_at IS NULL OR floor(extract(epoch FROM l.updated_at)) <= l.audio_mtime),
                   (SELECT array_agg(v.content) FROM lemma_version v WHERE v.lemma_id = l.id)
            FROM lemma l
            LEFT JOIN LATERAL (
                SELECT ls.script_id, ls.text FROM language_script s
                JOIN lemma_script ls ON ls.lemma_id = l.id AND ls.script_id = s.script_id
                WHERE s.language_code = l.language_code AND s.is_pronunciation
                LIMIT 1
            ) p ON true
            LEFT JOIN LATERAL (
                SELECT ls.script_id, ls.text FROM language_script s
                JOIN lemma_script ls ON ls.lemma_id = l.id AND ls.script_id = s.script_id
                WHERE s.language_code = l.language_code AND s.is_default
                LIMIT 1
            ) d ON true
            WHERE l.audio_mtime IS NOT NULL
            """
        )
    )
    batch: list[dict] = []
    for lemma_id, mtime, p_sid, p_text, d_sid, d_text, unchanged, versions in rows:
        script_id, spoken = (p_sid, p_text) if (p_text or "").strip() else (d_sid, d_text)
        spoken = (spoken or "").strip()
        if not spoken or not (unchanged or _all_versions_say(versions, script_id, spoken)):
            continue
        batch.append({
            "lemma_id": lemma_id,
            "text_key": _text_key(spoken),
            "asset_path": f"/assets/audio/{lemma_id}.mp3",
            "mtime": mtime,
        })
        if len(batch) >= _BATCH:
            op.bulk_insert(table, batch)
            batch = []
    if batch:
        op.bulk_insert(table, batch)


def downgrade() -> None:
    op.drop_table("lemma_audio")
