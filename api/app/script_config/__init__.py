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


def _romanization() -> tuple[dict[str, str], dict[str, str]]:
    raw = yaml.safe_load(Path(__file__).with_name("romanization.yaml").read_text(encoding="utf-8"))
    standards = {str(k): str(v).strip() for k, v in raw["standards"].items()}
    computed = {str(k): str(v) for k, v in raw.get("computed", {}).items()}
    if any(not text for text in standards.values()) or set(computed) - set(standards):
        raise ValueError("romanization.yaml: an empty standard, or a computed language without one")
    return standards, computed


# Language code -> how it is written in Latin letters; language code -> the method that computes
# it from the language's own script (``app/utils/romanize``).
ROMANIZATION, COMPUTED_ROMANIZATION = _romanization()


def romanization_standard(language: str) -> Optional[str]:
    """How ``language`` is written in Latin letters, for the word prompt; None: no standard, or
    one that code applies (the model is then not asked to)."""
    code = (language or "").strip().lower()
    return None if code in COMPUTED_ROMANIZATION else ROMANIZATION.get(code)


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
