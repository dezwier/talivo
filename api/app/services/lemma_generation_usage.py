"""Aggregate Gemini usage for bulk lemma generation (prefill, batch)."""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass
class LemmaGenerationRunStats:
    """Token and cost totals across one or more lemma generation API calls."""

    gemini_calls: int = 0
    total_prompt_tokens: int = 0
    total_output_tokens: int = 0
    total_tokens: int = 0
    total_cached_content_tokens: int = 0
    total_thoughts_tokens: int = 0
    total_cost_usd: float = 0.0
    total_cost_input_fresh_usd: float = 0.0
    total_cost_cache_read_usd: float = 0.0
    total_cost_output_visible_usd: float = 0.0
    total_cost_thoughts_usd: float = 0.0
    lemmas_generated: int = 0
    interrupted: bool = False
    model_name: str | None = None

    def add_usage(self, usage: dict[str, Any]) -> None:
        self.gemini_calls += 1
        self.total_prompt_tokens += int(usage.get("prompt_tokens", 0) or 0)
        self.total_output_tokens += int(usage.get("output_tokens", 0) or 0)
        self.total_tokens += int(usage.get("total_tokens", 0) or 0)
        self.total_cached_content_tokens += int(usage.get("cached_content_token_count", 0) or 0)
        self.total_thoughts_tokens += int(usage.get("thoughts_token_count", 0) or 0)
        self.total_cost_usd += float(usage.get("cost_usd", 0) or 0.0)
        bd = usage.get("cost_breakdown_usd")
        if isinstance(bd, dict):
            self.total_cost_input_fresh_usd += float(bd.get("input_fresh_usd", 0) or 0)
            self.total_cost_cache_read_usd += float(bd.get("cache_read_usd", 0) or 0)
            self.total_cost_output_visible_usd += float(bd.get("output_visible_usd", 0) or 0)
            self.total_cost_thoughts_usd += float(bd.get("thoughts_usd", 0) or 0)

    def add_imagen_usage(self, usage: dict[str, Any]) -> None:
        """Merge usage from ``generate_image_with_gemini`` (per-image billing, no text cache)."""
        self.gemini_calls += int(usage.get("images_generated", 0) or 1)
        self.total_cost_usd += float(usage.get("cost_usd", 0) or 0.0)
        bd = usage.get("cost_breakdown_usd")
        if isinstance(bd, dict):
            imagen_usd = float(bd.get("imagen_output_usd", 0) or 0)
            self.total_cost_output_visible_usd += imagen_usd

    def add_batch_total_usage(self, total_usage: dict[str, Any] | None) -> None:
        """Merge ``GenerateLemmasBatchResponse.total_token_usage`` (one row per batch call)."""
        if not total_usage:
            return
        usage_model = total_usage.get("model_name")
        if usage_model and isinstance(usage_model, str):
            if self.model_name is None:
                self.model_name = usage_model.strip()
            elif self.model_name != usage_model.strip():
                self.model_name = f"{self.model_name} (+others)"
        n_calls = int(total_usage.get("gemini_calls", 0) or 0)
        if n_calls <= 0:
            n_calls = max(1, int(total_usage.get("languages_in_batch", 0) or 0))
        self.gemini_calls += n_calls
        self.total_prompt_tokens += int(total_usage.get("prompt_tokens", 0) or 0)
        self.total_output_tokens += int(total_usage.get("output_tokens", 0) or 0)
        self.total_tokens += int(total_usage.get("total_tokens", 0) or 0)
        self.total_cached_content_tokens += int(
            total_usage.get("cached_content_token_count", 0) or 0
        )
        self.total_thoughts_tokens += int(total_usage.get("thoughts_token_count", 0) or 0)
        self.total_cost_usd += float(total_usage.get("cost_usd", 0) or 0.0)
        bd = total_usage.get("cost_breakdown_usd")
        if isinstance(bd, dict):
            self.total_cost_input_fresh_usd += float(bd.get("input_fresh_usd", 0) or 0)
            self.total_cost_cache_read_usd += float(bd.get("cache_read_usd", 0) or 0)
            self.total_cost_output_visible_usd += float(bd.get("output_visible_usd", 0) or 0)
            self.total_cost_thoughts_usd += float(bd.get("thoughts_usd", 0) or 0)


def print_lemma_generation_run_report(
    stats: LemmaGenerationRunStats,
    *,
    title: str = "lemma_prefill",
) -> None:
    status = "interrupted (KeyboardInterrupt)" if stats.interrupted else "complete"
    avg_cache = (
        stats.total_cached_content_tokens / stats.gemini_calls
        if stats.gemini_calls
        else 0.0
    )
    avg_cost_per_lemma = (
        stats.total_cost_usd / stats.lemmas_generated if stats.lemmas_generated else None
    )
    is_image = "image" in title
    lines = [
        "",
        f"========== {title} token / cost report ==========",
        f"Status: {status}",
        (
            f"Images generated: {stats.lemmas_generated}"
            if is_image
            else (
                f"Breakdowns generated: {stats.lemmas_generated}"
                if "grammar_breakdown" in title
                else f"Lemmas generated: {stats.lemmas_generated}"
            )
        ),
        (
            f"Imagen API calls: {stats.gemini_calls}"
            if is_image
            else f"Gemini calls (languages): {stats.gemini_calls}"
        ),
    ]
    if not is_image and stats.model_name:
        lines.append(f"Model: {stats.model_name}")
    if is_image:
        lines.append(
            "Note: Imagen is billed per output image; implicit text-token cache does not apply."
        )
    else:
        lines.extend(
            [
                f"Tokens — prompt (non-cached): {stats.total_prompt_tokens:,}  "
                f"output: {stats.total_output_tokens:,}  "
                f"thoughts: {stats.total_thoughts_tokens:,}  "
                f"total (API): {stats.total_tokens:,}",
                (
                    f"Implicit cache — prompt tokens read from cache (API): "
                    f"{stats.total_cached_content_tokens:,}"
                    + (f"  (avg {avg_cache:,.1f} / call)" if stats.gemini_calls else "")
                ),
            ]
        )
    lines.append(f"Total cost (USD, estimated): ${stats.total_cost_usd:.6f}")
    if avg_cost_per_lemma is not None:
        if is_image:
            lines.append(f"Avg cost per image generated (USD): ${avg_cost_per_lemma:.6f}")
        elif "grammar_breakdown" in title:
            lines.append(f"Avg cost per breakdown generated (USD): ${avg_cost_per_lemma:.6f}")
        else:
            lines.append(f"Avg cost per lemma generated (USD): ${avg_cost_per_lemma:.6f}")
    elif is_image:
        lines.append("Avg cost per image generated (USD): n/a (no images generated)")
    elif "grammar_breakdown" in title:
        lines.append("Avg cost per breakdown generated (USD): n/a (no breakdowns generated)")
    else:
        lines.append("Avg cost per lemma generated (USD): n/a (no lemmas generated)")
    if is_image:
        lines.append(
            f"Imagen output (USD, estimated): ${stats.total_cost_output_visible_usd:.6f}"
        )
        lines.append(
            "Pricing reference: https://cloud.google.com/vertex-ai/generative-ai/pricing (Imagen 4 Ultra)"
        )
    else:
        lines.append(
            "Cost breakdown (USD) — input (non-cached): "
            f"${stats.total_cost_input_fresh_usd:.6f}  cache read: ${stats.total_cost_cache_read_usd:.6f}  "
            f"output (visible): ${stats.total_cost_output_visible_usd:.6f}  "
            f"thoughts (billed as output): ${stats.total_cost_thoughts_usd:.6f}"
        )
        lines.append(
            "Pricing reference: https://ai.google.dev/gemini-api/docs/pricing (Standard paid, text)"
        )
    lines.extend(
        [
            "===============================================",
            "",
        ]
    )
    print("\n".join(lines), flush=True)
