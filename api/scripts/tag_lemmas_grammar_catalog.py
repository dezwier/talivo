#!/usr/bin/env python3
"""Shim: implementation is in app.crons.jobs.grammar_tag_lemmas."""
import sys
from pathlib import Path

_API_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(_API_ROOT))

from app.crons.jobs.grammar_tag_lemmas import main  # noqa: E402

if __name__ == "__main__":
    raise SystemExit(main())
