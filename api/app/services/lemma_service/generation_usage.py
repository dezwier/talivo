"""Token and cost totals for one bulk run (prefill crons), printed at the end.

Every call is also recorded per call in ``lfd_llm_usage`` (shared lfd-llm); this is
only the terminal summary of one run.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass
class LemmaGenerationRunStats:
    """Totals across the LLM calls of one run."""

    llm_calls: int = 0
    total_prompt_tokens: int = 0
    total_output_tokens: int = 0
    total_tokens: int = 0
    total_cached_content_tokens: int = 0
    total_cost_usd: float = 0.0
    lemmas_generated: int = 0
    interrupted: bool = False
    model_name: str | None = None

    def add_usage(self, usage: dict[str, Any], *, calls: int = 1) -> None:
        self.llm_calls += calls
        self.total_prompt_tokens += int(usage.get("prompt_tokens", 0) or 0)
        self.total_output_tokens += int(usage.get("output_tokens", 0) or 0)
        self.total_tokens += int(usage.get("total_tokens", 0) or 0)
        self.total_cached_content_tokens += int(usage.get("cached_content_token_count", 0) or 0)
        self.total_cost_usd += float(usage.get("cost_usd", 0) or 0.0)
        model = usage.get("model_name")
        if isinstance(model, str) and model.strip():
            if self.model_name is None:
                self.model_name = model.strip()
            elif self.model_name != model.strip() and not self.model_name.endswith("(+others)"):
                self.model_name = f"{self.model_name} (+others)"

    def add_batch_total_usage(self, total_usage: dict[str, Any] | None) -> None:
        """Merge ``GenerateLemmasBatchResponse.total_token_usage`` (one row per batch call)."""
        if not total_usage:
            return
        calls = int(total_usage.get("llm_calls", 0) or 0)
        if calls <= 0:
            calls = max(1, int(total_usage.get("languages_in_batch", 0) or 0))
        self.add_usage(total_usage, calls=calls)


def print_lemma_generation_run_report(
    stats: LemmaGenerationRunStats,
    *,
    title: str = "lemma_prefill",
) -> None:
    status = "interrupted (KeyboardInterrupt)" if stats.interrupted else "complete"
    noun = (
        "images" if "image" in title
        else "breakdowns" if "grammar_breakdown" in title
        else "lemmas"
    )
    lines = [
        "",
        f"========== {title} token / cost report ==========",
        f"Status: {status}",
        f"{noun.capitalize()} generated: {stats.lemmas_generated}",
        f"LLM calls: {stats.llm_calls}",
    ]
    if stats.model_name:
        lines.append(f"Model: {stats.model_name}")
    if noun != "images":
        lines.append(
            f"Tokens — prompt: {stats.total_prompt_tokens:,} "
            f"(cached: {stats.total_cached_content_tokens:,})  "
            f"output: {stats.total_output_tokens:,}  total: {stats.total_tokens:,}"
        )
    lines.append(f"Total cost (USD, estimated): ${stats.total_cost_usd:.6f}")
    if stats.lemmas_generated:
        lines.append(
            f"Avg cost per {noun[:-1]} generated (USD): "
            f"${stats.total_cost_usd / stats.lemmas_generated:.6f}"
        )
    lines.extend(["===============================================", ""])
    print("\n".join(lines), flush=True)
