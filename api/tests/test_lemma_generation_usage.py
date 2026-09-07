"""Lemma generation usage aggregation."""
from app.services.lemma_service.generation_usage import LemmaGenerationRunStats
from app.services.prompt_service import build_lemma_static_user_prefix


def test_add_batch_total_usage_aggregates_cached_tokens():
    stats = LemmaGenerationRunStats()
    stats.add_batch_total_usage(
        {
            "prompt_tokens": 100,
            "output_tokens": 50,
            "total_tokens": 150,
            "cached_content_token_count": 800,
            "thoughts_token_count": 10,
            "cost_usd": 0.01,
            "cost_breakdown_usd": {
                "input_fresh_usd": 0.004,
                "cache_read_usd": 0.001,
                "output_visible_usd": 0.004,
                "thoughts_usd": 0.001,
                "total_usd": 0.01,
            },
            "gemini_calls": 1,
        }
    )
    assert stats.gemini_calls == 1
    assert stats.total_cached_content_tokens == 800
    assert stats.total_cost_cache_read_usd == 0.001


def test_print_report_includes_avg_cost_per_lemma(capsys):
    stats = LemmaGenerationRunStats(
        lemmas_generated=4,
        total_cost_usd=0.08,
        gemini_calls=4,
    )
    from app.services.lemma_service.generation_usage import print_lemma_generation_run_report

    print_lemma_generation_run_report(stats, title="test")
    out = capsys.readouterr().out
    assert "Avg cost per lemma generated (USD): $0.020000" in out


def test_cached_system_instruction_stable_for_same_language():
    scripts = [
        {"script_code": "latin", "script_name": "Latin", "is_default": True},
    ]
    a = build_lemma_static_user_prefix(
        target_language="nl",
        scripts=scripts,
        entry_kind="word",
        has_gender=True,
        has_multiple_articles=True,
    )
    b = build_lemma_static_user_prefix(
        target_language="nl",
        scripts=scripts,
        entry_kind="word",
        has_gender=True,
        has_multiple_articles=True,
    )
    assert a == b
