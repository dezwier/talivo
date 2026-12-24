"""How each script is taught as symbol cards: read once from ``scripts.yaml`` at import.

The decks themselves are in ``services/symbol_service/content/``; this says which scripts have
decks, how a drawing of each is checked, and what to look at again when the tools improve."""
from pathlib import Path
from typing import Literal, Optional

import yaml
from pydantic import BaseModel, ConfigDict, Field


class ScriptConfig(BaseModel):
    """One script (``script.code``)."""
    model_config = ConfigDict(extra="forbid", frozen=True)

    # live: decks ship. planned: fits, not written yet. no: taught elsewhere (its symbols are words).
    status: Literal["live", "planned", "no"]
    # About how many symbols a learner meets.
    size: str = Field(min_length=1)
    # Language code -> the handwriting model that reads a drawing (ML Kit Digital Ink tag);
    # null: no model, the learner judges their own drawing.
    languages: dict[str, Optional[str]] = Field(default_factory=dict)
    # How its cards are made: what a card is, what is drawn, what is spoken.
    decisions: tuple[str, ...] = ()
    # What to look at again when handwriting, speech or language models get better.
    revisit: tuple[str, ...] = ()


def load_scripts(path: Optional[Path] = None) -> dict[str, ScriptConfig]:
    source = path or Path(__file__).with_name("scripts.yaml")
    raw = yaml.safe_load(source.read_text(encoding="utf-8"))
    if not isinstance(raw, dict) or not raw:
        raise ValueError(f"Expected a mapping in {source.name}")
    return {str(code): ScriptConfig.model_validate(entry) for code, entry in raw.items()}


SCRIPTS = load_scripts()


def handwriting_model(script_code: str, language: str) -> Optional[str]:
    """The model that reads ``language`` written in ``script_code``; None when there is none."""
    script = SCRIPTS.get(script_code)
    return script.languages.get((language or "").strip().lower()) if script else None
