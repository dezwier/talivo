#!/usr/bin/env python3
"""Fail when files grow past their size budget.

Two checks run:

1. Per-file line caps, by area (see ``RULES``).
2. Combined line counts for Dart ``part`` libraries, discovered by parsing
   ``part '...';`` directives rather than by hand-maintained file lists.

Files that already exceed their cap are recorded in ``hotspot_allowlist.json``
with their exact current line count, so any growth fails immediately while
reductions are permanent. Run ``make hotspot-baseline`` after a split lands to
re-record the new counts.

An allowlist entry whose file has dropped back under its cap is a failure: the
entry is obsolete and must be deleted. That keeps the allowlist from filling up
with entries that no longer guard anything.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
ALLOWLIST_PATH = Path(__file__).resolve().parent / "hotspot_allowlist.json"

PART_DIRECTIVE = re.compile(r"^part\s+'([^']+)'\s*;", re.MULTILINE)


@dataclass(frozen=True)
class Rule:
    """A per-file line cap applied to every file matching ``globs`` under ``root``."""

    name: str
    root: str
    globs: tuple[str, ...]
    max_lines: int
    exclude: tuple[str, ...] = ()


# Dart cap mirrors the 800-line target in AGENTS.md and
# .cursor/rules/dart-file-length.mdc. Generated localisations are exempt.
RULES = (
    Rule(
        name="dart",
        root="app/lib",
        globs=("**/*.dart",),
        max_lines=800,
        exclude=("app/lib/src/l10n/generated/",),
    ),
    Rule(
        name="python",
        root="api/app",
        globs=("**/*.py",),
        max_lines=600,
    ),
    Rule(
        name="typescript",
        root="admin-web/src",
        globs=("**/*.ts", "**/*.tsx"),
        max_lines=600,
    ),
)

# Combined cap for a Dart `part` library (host file plus all of its parts).
# AGENTS.md prefers importable siblings over growing a part library.
PART_LIBRARY_MAX_LINES = 1200


def count_lines(path: Path) -> int:
    with path.open("r", encoding="utf-8") as file:
        return sum(1 for _ in file)


def rel(path: Path) -> str:
    return path.relative_to(REPO_ROOT).as_posix()


def iter_rule_files(rule: Rule) -> list[Path]:
    root = REPO_ROOT / rule.root
    if not root.is_dir():
        return []
    seen: set[Path] = set()
    for glob in rule.globs:
        for path in root.glob(glob):
            if path.is_file():
                seen.add(path)
    kept = [p for p in seen if not any(rel(p).startswith(x) for x in rule.exclude)]
    return sorted(kept)


def measure_files() -> dict[str, int]:
    """Line count for every file covered by a per-file rule."""
    sizes: dict[str, int] = {}
    for rule in RULES:
        for path in iter_rule_files(rule):
            sizes[rel(path)] = count_lines(path)
    return sizes


def rule_for(path: str) -> Rule | None:
    for rule in RULES:
        if not path.startswith(f"{rule.root}/"):
            continue
        if any(path.startswith(x) for x in rule.exclude):
            continue
        suffix = Path(path).suffix
        if any(glob.endswith(suffix) for glob in rule.globs):
            return rule
    return None


def measure_part_libraries() -> tuple[dict[str, int], list[str]]:
    """Combined line counts for Dart ``part`` libraries, plus any dangling parts.

    Returns a mapping of host path to combined line count (host + parts), and a
    list of ``part`` directives that point at a file which does not exist.
    """
    libraries: dict[str, int] = {}
    dangling: list[str] = []
    dart_root = REPO_ROOT / "app/lib"
    for host in sorted(dart_root.rglob("*.dart")):
        path = rel(host)
        if path.startswith("app/lib/src/l10n/generated/"):
            continue
        text = host.read_text(encoding="utf-8")
        parts = PART_DIRECTIVE.findall(text)
        if not parts:
            continue
        total = len(text.splitlines())
        for part in parts:
            target = (host.parent / part).resolve()
            if not target.is_file():
                dangling.append(f"{path} -> {part}")
                continue
            total += count_lines(target)
        libraries[path] = total
    return libraries, dangling


def load_allowlist() -> dict[str, dict[str, int]]:
    if not ALLOWLIST_PATH.is_file():
        return {"files": {}, "part_libraries": {}}
    data = json.loads(ALLOWLIST_PATH.read_text(encoding="utf-8"))
    return {
        "files": data.get("files", {}),
        "part_libraries": data.get("part_libraries", {}),
    }


def write_allowlist(files: dict[str, int], part_libraries: dict[str, int]) -> None:
    payload = {
        "_comment": (
            "Files that exceed the size budget in check_hotspots.py, with their "
            "current line count. Growth fails CI; reductions are permanent. "
            "Regenerate with `make hotspot-baseline` after a split lands."
        ),
        "files": dict(sorted(files.items())),
        "part_libraries": dict(sorted(part_libraries.items())),
    }
    ALLOWLIST_PATH.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def build_baseline() -> tuple[dict[str, int], dict[str, int]]:
    """Current violators of each cap, with their exact line counts."""
    files = {
        path: size
        for path, size in measure_files().items()
        if (rule := rule_for(path)) is not None and size > rule.max_lines
    }
    libraries, _ = measure_part_libraries()
    part_libraries = {
        path: size for path, size in libraries.items() if size > PART_LIBRARY_MAX_LINES
    }
    return files, part_libraries


def check_group(
    label: str,
    actual: dict[str, int],
    allowed: dict[str, int],
    cap_for,
) -> tuple[list[str], list[str]]:
    """Compare measured sizes against the caps and the allowlist.

    Returns ``(failures, ratchets)``.
    """
    failures: list[str] = []
    ratchets: list[str] = []

    for path, limit in sorted(allowed.items()):
        if path not in actual:
            failures.append(
                f"{label} {path}: allowlisted but not found - "
                "delete the stale allowlist entry"
            )
            continue
        size = actual[path]
        cap = cap_for(path)
        if cap is None:
            failures.append(f"{label} {path}: allowlisted but no rule applies")
        elif size > limit:
            failures.append(
                f"{label} {path}: {size} lines, was allowed {limit} "
                f"(+{size - limit}) - do not grow a known hotspot"
            )
        elif size <= cap:
            failures.append(
                f"{label} {path}: {size} lines is back under the {cap} cap - "
                "remove it from the allowlist"
            )
        elif size < limit:
            ratchets.append(f"{label} {path}: {size} lines, allowlist says {limit}")

    for path, size in sorted(actual.items()):
        if path in allowed:
            continue
        cap = cap_for(path)
        if cap is not None and size > cap:
            failures.append(
                f"{label} {path}: {size} lines exceeds the {cap} cap - "
                "split it, or add it to the allowlist with a reason"
            )

    return failures, ratchets


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--baseline",
        action="store_true",
        help="rewrite the allowlist from current line counts",
    )
    args = parser.parse_args()

    if args.baseline:
        files, part_libraries = build_baseline()
        write_allowlist(files, part_libraries)
        print(
            f"Wrote {ALLOWLIST_PATH.relative_to(REPO_ROOT)}: "
            f"{len(files)} file(s), {len(part_libraries)} part library(ies)."
        )
        return 0

    allowlist = load_allowlist()
    file_sizes = measure_files()
    libraries, dangling = measure_part_libraries()

    failures: list[str] = []
    ratchets: list[str] = []

    for entry in dangling:
        failures.append(f"part directive points at a missing file: {entry}")

    file_failures, file_ratchets = check_group(
        "file",
        file_sizes,
        allowlist["files"],
        lambda path: (rule.max_lines if (rule := rule_for(path)) else None),
    )
    library_failures, library_ratchets = check_group(
        "part library",
        libraries,
        allowlist["part_libraries"],
        lambda _path: PART_LIBRARY_MAX_LINES,
    )
    failures += file_failures + library_failures
    ratchets += file_ratchets + library_ratchets

    caps = ", ".join(f"{rule.name} {rule.max_lines}" for rule in RULES)
    print(f"Hotspot size check ({caps}, part library {PART_LIBRARY_MAX_LINES})")
    print(
        f"Measured {len(file_sizes)} file(s) and {len(libraries)} part library(ies); "
        f"{len(allowlist['files'])} file(s) and "
        f"{len(allowlist['part_libraries'])} part library(ies) allowlisted."
    )

    if ratchets:
        print("\nShrunk since the last baseline - run `make hotspot-baseline`:")
        for line in ratchets:
            print(f"  {line}")

    if failures:
        print("\nFailures:")
        for line in failures:
            print(f"  {line}")
        return 1

    print("\nAll files within budget.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
