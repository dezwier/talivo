"""SQL predicates for saved outputs. Missing work and human entries have no generation."""

from collections import Counter, defaultdict

from sqlalchemy import Text, any_, exists, false, literal, or_, select
from sqlalchemy.dialects.postgresql import ARRAY
from sqlmodel import Session

from app.llm_config.versions import prompt_status
from app.models.models import GrammarBreakdown, Lemma, LemmaVersion
from app.services.admin_cards.filters import MISSING, CardsFilter
from app.services.ai_model_service import current_model


def _matches(session: Session, column, status: str):
    if status == "untracked":
        return column.is_(None)
    # Compare each distinct scope once, never load the generated text or page before filtering.
    versions = session.exec(select(column).where(column.isnot(None)).distinct()).scalars()
    matches = [v for v in versions if prompt_status(v) == status]
    # With many language pairs the set can exceed PostgreSQL's bind parameter limit.
    if session.get_bind().dialect.name == "postgresql":
        return column == any_(literal(matches, type_=ARRAY(Text())))
    return column.in_(matches)


def _stale(session: Session, column):
    """Not made with today's instructions: outdated, or none recorded."""
    return or_(column.is_(None), _matches(session, column, "outdated"))


def stale_lemma_versions(session: Session, f: CardsFilter) -> list:
    """With ``stale_prompts``: the target model's versions a generate button makes again."""
    if not f.stale_prompts or f.prompt_status or f.model == MISSING:
        return []
    return [_stale(session, LemmaVersion.prompt_version)]


def stale_breakdown(session: Session, f: CardsFilter):
    """With ``stale_prompts``: SQL for a breakdown whose instructions are not today's; else None."""
    if not f.stale_prompts or f.prompt_status or f.model == MISSING:
        return None
    return _stale(session, GrammarBreakdown.prompt_version)


def lemma_versions(session: Session, f: CardsFilter) -> list:
    if not f.prompt_status:
        return []
    if f.model == MISSING:
        return [false()]
    return [
        *([LemmaVersion.model == f.model] if f.model else []),
        _matches(session, LemmaVersion.prompt_version, f.prompt_status),
    ]


def lemma_prompt(session: Session, f: CardsFilter) -> list:
    conditions = lemma_versions(session, f)
    if not conditions:
        return []
    return [exists().where(LemmaVersion.lemma_id == Lemma.id, *conditions).correlate_except(LemmaVersion)]


def breakdown_prompt(session: Session, f: CardsFilter) -> list:
    if not f.prompt_status:
        return []
    if f.model == MISSING:
        return [false()]
    return [_matches(session, GrammarBreakdown.prompt_version, f.prompt_status)]


def target_prompt_matches(conditions: list):
    """Only allow same-model reruns when the target version itself matches."""
    return exists().where(
        LemmaVersion.lemma_id == Lemma.id,
        LemmaVersion.model == current_model("text"), *conditions,
    ).correlate_except(LemmaVersion)


PROMPT_STATES = ("current", "outdated", "untracked")


def prompt_counts(rows) -> dict:
    """(key, prompt version, count) rows -> key -> how many are current, outdated, untracked."""
    out: dict = defaultdict(Counter)
    for key, version, count in rows:
        out[key][prompt_status(version)] += int(count)
    return out


def prompt_fields(counts: Counter) -> dict[str, int]:
    return {f"prompt_{state}": int(counts.get(state, 0)) for state in PROMPT_STATES}
