#!/usr/bin/env python3
"""Enforce the Flutter layering and naming rules documented in AGENTS.md.

The vocabulary in AGENTS.md drifted because nothing checked it. This guard
makes the documented rules executable:

  1. ``domain/`` imports neither ``data/`` nor ``presentation/``, and no
     Flutter UI library.
  2. ``data/`` does not import ``presentation/`` and does not build widgets.
  3. ``presentation/`` does not construct ``ApiClient`` directly.
  4. The banned suffixes ``_manager`` / ``_handlers`` / ``_helpers`` are unused.
  5. ``*_state.dart`` is the ``State<T>`` of a ``StatefulWidget``.
  6. Feature code lives in ``data/``, ``domain/`` or ``presentation/``.

Run from the repository root: ``python scripts/check_flutter_layering.py``.
"""

from __future__ import annotations

import pathlib
import re
import sys

APP = pathlib.Path("app/lib/src")
FEATURES = APP / "features"

# "state" here means the value of a filter, not a widget's State.
STATE_SUFFIX_EXCEPTIONS = {"features/shared/domain/base_filter_state.dart"}

# Feature-level directories that predate the data/domain/presentation split and
# are documented in AGENTS.md as app-wide rather than feature-owned.
ALLOWED_NON_LAYER_DIRS = {"providers", "services"}

UI_LIBRARIES = ("package:flutter/material.dart", "package:flutter/cupertino.dart")

BANNED_SUFFIXES = ("_manager.dart", "_handlers.dart", "_helpers.dart")


def rel(path: pathlib.Path) -> str:
    return path.relative_to(APP).as_posix()


def dart_files(root: pathlib.Path) -> list[pathlib.Path]:
    if not root.exists():
        return []
    return sorted(p for p in root.rglob("*.dart") if "l10n/generated" not in p.as_posix())


def check() -> list[str]:
    problems: list[str] = []
    files = dart_files(FEATURES)

    for path in files:
        src = path.read_text(encoding="utf-8")
        posix = path.as_posix()
        layer = None
        for candidate in ("domain", "data", "presentation"):
            if f"/{candidate}/" in posix:
                layer = candidate
                break

        if layer == "domain":
            for bad in ("/data/", "/presentation/"):
                if re.search(rf"^import .*{re.escape(bad)}", src, re.M):
                    problems.append(f"{rel(path)}: domain/ imports {bad.strip('/')}/")
            for lib in UI_LIBRARIES + ("package:flutter/widgets.dart",):
                if f"import '{lib}'" in src:
                    problems.append(f"{rel(path)}: domain/ imports Flutter UI ({lib})")

        if layer == "data":
            if re.search(r"^import .*/presentation/", src, re.M):
                problems.append(f"{rel(path)}: data/ imports presentation/")
            if re.search(r"extends (StatelessWidget|StatefulWidget)\b", src):
                problems.append(f"{rel(path)}: data/ declares a Widget")
            if re.search(r"^\s*Widget build\(", src, re.M):
                problems.append(f"{rel(path)}: data/ has a build() method")

        if layer == "presentation" and re.search(r"\bApiClient\(", src):
            problems.append(f"{rel(path)}: presentation/ constructs ApiClient directly")

        if path.name.endswith(BANNED_SUFFIXES):
            problems.append(f"{rel(path)}: banned suffix (see AGENTS.md vocabulary)")

        if path.name.endswith("_state.dart") and rel(path) not in STATE_SUFFIX_EXCEPTIONS:
            is_state = re.search(r"extends (?:Consumer)?State<", src)
            is_part = src.lstrip().startswith("part of")
            if not (is_state or is_part):
                problems.append(
                    f"{rel(path)}: *_state.dart is not a State<T> "
                    f"(use *_view.dart for a StatelessWidget)"
                )

    for feature in sorted(p for p in FEATURES.iterdir() if p.is_dir()):
        for sub in sorted(p for p in feature.iterdir() if p.is_dir()):
            if sub.name in ("data", "domain", "presentation"):
                continue
            if sub.name in ALLOWED_NON_LAYER_DIRS:
                continue
            problems.append(
                f"{rel(sub)}/: feature code must live in data/, domain/ or presentation/"
            )

    return problems


def main() -> int:
    if not FEATURES.exists():
        print(f"error: {FEATURES} not found; run from the repository root", file=sys.stderr)
        return 2

    problems = check()
    scanned = len(dart_files(FEATURES))
    if problems:
        print(f"Flutter layering check FAILED ({len(problems)} problems):\n")
        for problem in problems:
            print(f"  {problem}")
        print(f"\nSee the Vocabulary and Flutter layering sections of AGENTS.md.")
        return 1

    print(f"Flutter layering check passed ({scanned} files).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
