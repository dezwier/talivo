"""Each process imports its modules in its own order: one that works in the test session (where
everything is already imported) can still be circular in a fresh process, as the admin worker's
was (admin_cron_run_service -> admin_cards -> grammar_breakdown_service -> lemma_service).
The notes and lemma packages import each other's modules: either may load first. Pack access
lives outside topic_service: exports reached it through topic_service -> user_service -> exports."""

import os
import subprocess
import sys
from pathlib import Path

import pytest

API = Path(__file__).resolve().parents[1]
MODULES = [
    "app.worker",
    "app.services.admin_cron_run_service.service",
    "app.services.admin_cards.candidates",
    "app.services.breakdown_visibility",
    "app.crons.jobs.grammar_breakdown_prefill.job",
    "app.services.lemma_service",
    "app.services.grammar_breakdown_service",
    "app.services.lemma_service.versions",
    "app.services.lemma_service.service",
    "app.services.lemma_service.mutation",
    "app.services.lemma_service.delete",
    "app.services.grammar_breakdown_service.card_prefill",
    "app.services.flashcard_export_service.exports",
    "app.services.pack_access",
]


@pytest.mark.parametrize("module", MODULES)
def test_imports_in_a_fresh_process(module):
    done = subprocess.run(
        [sys.executable, "-c", f"import {module}"], cwd=API, env=dict(os.environ), capture_output=True, text=True, timeout=120,
    )
    assert done.returncode == 0, done.stderr[-2000:]
