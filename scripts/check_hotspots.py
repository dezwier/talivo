#!/usr/bin/env python3
"""Fail when known complexity hotspots grow above thresholds."""

from __future__ import annotations

from pathlib import Path
import sys


REPO_ROOT = Path(__file__).resolve().parents[1]

# Keep thresholds slightly above current sizes so existing code passes while
# stopping further growth during refactors.
HOTSPOT_THRESHOLDS = {
    "app/lib/src/features/learn/presentation/screens/learn_screen_state.dart": 1200,
    "api/app/api/v1/endpoints/topics_read.py": 450,
    "api/app/api/v1/endpoints/topics_sharing.py": 430,
    "api/app/api/v1/endpoints/topics_shared.py": 400,
    "api/app/api/v1/endpoints/auth_profile.py": 430,
    "api/app/api/v1/endpoints/auth_login.py": 420,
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
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
