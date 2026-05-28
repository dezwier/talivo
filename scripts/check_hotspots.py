#!/usr/bin/env python3
"""Fail when known complexity hotspots grow above thresholds."""

from __future__ import annotations

from pathlib import Path
import sys


REPO_ROOT = Path(__file__).resolve().parents[1]

# Keep thresholds slightly above current sizes so existing code passes while
# stopping further growth during refactors.
HOTSPOT_THRESHOLDS = {
    "app/lib/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_section.dart": 900,
    "app/lib/src/features/learn/presentation/screens/learn_screen_state.dart": 1200,
    "app/lib/src/features/dictionary/presentation/screens/dictionary_screen_state.dart": 900,
    # Split from former auth_service.dart; main profile/auth HTTP client.
    "app/lib/src/features/profile/data/auth_profile_api.dart": 500,
    "app/lib/src/features/shared/providers/auth_provider.dart": 740,
    "api/app/api/v1/endpoints/admin.py": 1200,
    "api/app/api/v1/endpoints/topics_read.py": 450,
    "api/app/api/v1/endpoints/topics_sharing.py": 430,
    "api/app/api/v1/endpoints/auth_profile.py": 430,
    "api/app/api/v1/endpoints/auth_login.py": 420,
    "api/app/api/v1/endpoints/user_lemma_stats.py": 940,
    "api/app/api/v1/endpoints/lemma.py": 840,
    "api/app/services/admin_cron_run_service.py": 980,
    "api/app/services/image_service.py": 850,
    # Split from former user_service.py / concept_service.py monoliths.
    "api/app/services/user_service/destructive.py": 450,
    "api/app/services/concept_service/crud.py": 400,
    "admin-web/src/features/learn/LearnTab.tsx": 1260,
}

LIBRARY_THRESHOLDS = {
    "dictionary_item_library": {
        "max_lines": 4100,
        "files": [
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_state.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_state_actions.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_state_asymmetric.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_state_flip.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_state_grammar.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_face_extension.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_face_language.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_face_language_eval.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_face_language_section.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_face_sections.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_face_explanation_bilingual.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_fading_tags_row.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item_overview_info.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_centered_metadata.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_collector_image.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_image_action_overlay.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_placeholders.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_tutorial.dart",
            "app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_types.dart",
        ],
    },
    "learn_screen_library": {
        "max_lines": 1950,
        "files": [
            "app/lib/src/features/learn/presentation/screens/learn_screen.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_state.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_bootstrap_coordinator.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_filter_prefs_coordinator.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_filter_sheet.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_leitner_extension.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_leitner_interval_formatter.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_lesson_lifecycle_coordinator.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_listeners.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_refresh_coordinator.dart",
            "app/lib/src/features/learn/presentation/screens/learn_screen_workout_refresh_coordinator.dart",
        ],
    },
}


def count_lines(path: Path) -> int:
    with path.open("r", encoding="utf-8") as file:
        return sum(1 for _ in file)


def main() -> int:
    failed = False
    print("Hotspot line-count check")
    for rel_path, max_lines in HOTSPOT_THRESHOLDS.items():
        abs_path = REPO_ROOT / rel_path
        if not abs_path.exists():
            print(f"[FAIL] Missing hotspot file: {rel_path}")
            failed = True
            continue
        line_count = count_lines(abs_path)
        status = "OK" if line_count <= max_lines else "FAIL"
        print(f"[{status}] {rel_path}: {line_count} lines (max {max_lines})")
        if line_count > max_lines:
            failed = True
    print("Hotspot library combined line-count check")
    for library_name, config in LIBRARY_THRESHOLDS.items():
        max_lines = config["max_lines"]
        total_lines = 0
        missing_files: list[str] = []
        for rel_path in config["files"]:
            abs_path = REPO_ROOT / rel_path
            if not abs_path.exists():
                missing_files.append(rel_path)
                continue
            total_lines += count_lines(abs_path)
        if missing_files:
            print(
                f"[FAIL] {library_name}: missing {len(missing_files)} file(s) in library set"
            )
            for missing_file in missing_files:
                print(f"       - {missing_file}")
            failed = True
            continue
        status = "OK" if total_lines <= max_lines else "FAIL"
        print(f"[{status}] {library_name}: {total_lines} lines (max {max_lines})")
        if total_lines > max_lines:
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
