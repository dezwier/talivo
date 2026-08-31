"""Parse and dump grammar catalog YAML in the on-disk pair-file shape."""
from __future__ import annotations

import re
from pathlib import Path

import yaml

from app.services.grammar_catalog_service.catalog_upsert import CatalogEntry

REQUIRED_ENTRY_KEYS = frozenset({"description", "example", "cefr"})
CEFR_LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
CATEGORY_ORDER = (
    "introduction",
    "phonology",
    "orthography",
    "morphology",
    "syntax",
    "lexicon_semantics",
    "pragmatics",
    "discourse",
)
_CATEGORY_ALIASES = {
    "lexicon": "lexicon_semantics",
    "lexicon-semantics": "lexicon_semantics",
    "lexicon_sementics": "lexicon_semantics",
    "orto": "orthography",
    "ortography": "orthography",
    "morfology": "morphology",
    "phono": "phonology",
    "morpho": "morphology",
}
# Category must start with a letter; later segments may start with a digit
# (e.g. lexicon_semantics.numbers.1_to_10).
_NAME_RE = re.compile(r"^[a-z][a-z0-9_-]*(?:\.[a-z0-9][a-z0-9_-]*){1,3}$")
_FEATURE_KEYS = frozenset({"name", "description", "example", "cefr"})

DEFAULT_YAML_DIR = (
    Path(__file__).resolve().parents[3] / "assets" / "yaml" / "grammar_catalog"
)


def yaml_path_for_pair(stem: str, yaml_dir: Path | None = None) -> Path:
    directory = yaml_dir if yaml_dir is not None else DEFAULT_YAML_DIR
    return directory / f"{stem}.yaml"


def parse_catalog_mapping(raw: object, *, source: str) -> list[CatalogEntry]:
    if not isinstance(raw, dict):
        raise ValueError(f"{source}: root must be a mapping, got {type(raw).__name__}")
    out: list[CatalogEntry] = []
    for step, (name, payload) in enumerate(raw.items(), start=1):
        if not isinstance(name, str):
            raise ValueError(f"{source}: key must be str, got {type(name).__name__}")
        if not isinstance(payload, dict):
            raise ValueError(f"{source}: entry {name!r} must be a mapping")
        missing = REQUIRED_ENTRY_KEYS - payload.keys()
        if missing:
            raise ValueError(f"{source}: entry {name!r} missing keys: {sorted(missing)}")
        desc = payload["description"]
        ex = payload["example"]
        cefr = payload["cefr"]
        if not isinstance(desc, str) or not isinstance(ex, str) or not isinstance(cefr, str):
            raise ValueError(f"{source}: entry {name!r} description/example/cefr must be strings")
        cefr_norm = cefr.strip().upper()
        if len(cefr_norm) > 4:
            raise ValueError(f"{source}: entry {name!r} cefr longer than 4 chars: {cefr_norm!r}")
        out.append((step, name.strip(), desc.strip(), ex.strip(), cefr_norm))
    return out


def dump_catalog_entries(entries: list[CatalogEntry]) -> str:
    mapping: dict[str, dict[str, str]] = {}
    for _step, name, description, example, cefr in entries:
        mapping[name] = {
            "description": description,
            "example": example,
            "cefr": cefr,
        }
    dumped = yaml.safe_dump(
        mapping,
        allow_unicode=True,
        default_flow_style=False,
        sort_keys=False,
        width=100,
    )
    return dumped if dumped.endswith("\n") else dumped + "\n"


def write_catalog_yaml(path: Path, entries: list[CatalogEntry]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(dump_catalog_entries(entries), encoding="utf-8")
    tmp.replace(path)


def _normalize_name(raw: str) -> str:
    name = raw.strip().lower().replace(" ", "_")
    parts = [p for p in name.split(".") if p]
    if not parts:
        return name
    parts[0] = _CATEGORY_ALIASES.get(parts[0], parts[0])
    return ".".join(parts)


def _normalize_cefr(raw: str) -> str:
    return raw.strip().upper()


def features_from_llm_payload(data: object) -> list[dict[str, str]]:
    """Accept ``{features: [...]}``, a name→payload mapping, or a raw list."""
    if isinstance(data, dict) and "features" in data:
        inner = data["features"]
        if isinstance(inner, list):
            return [item for item in inner if isinstance(item, dict)]
        if isinstance(inner, dict):
            data = inner
        else:
            raise ValueError("LLM features must be a list or mapping")
    if isinstance(data, list):
        return [item for item in data if isinstance(item, dict)]
    if isinstance(data, dict):
        out: list[dict[str, str]] = []
        for name, payload in data.items():
            if name == "features":
                continue
            if not isinstance(payload, dict):
                continue
            row = dict(payload)
            row.setdefault("name", str(name))
            out.append(row)
        if out:
            return out
    raise ValueError("LLM output must be a feature list or name mapping")


def catalog_entries_from_features(
    features: list[dict[str, str]],
    *,
    count: int,
    source: str = "llm",
) -> list[CatalogEntry]:
    """Validate LLM feature dicts and return ordered catalog entries.

    ``count`` is a minimum (80% slack). Larger catalogs are accepted.
    """
    if not features:
        raise ValueError(f"{source}: no features")

    seen: set[str] = set()
    rows: list[tuple[str, str, str, str]] = []
    skipped: list[str] = []
    for item in features:
        extra = set(item.keys()) - _FEATURE_KEYS
        name = _normalize_name(str(item.get("name") or ""))
        desc = str(item.get("description") or "").strip()
        example = str(item.get("example") or "").strip()
        cefr = _normalize_cefr(str(item.get("cefr") or ""))
        if extra and not name:
            skipped.append(f"missing name (keys={sorted(item.keys())})")
            continue
        if not name or not _NAME_RE.match(name):
            skipped.append(f"invalid name {name!r}")
            continue
        if name in seen:
            skipped.append(f"duplicate name {name!r}")
            continue
        if not desc or not example:
            skipped.append(f"{name!r} empty description or example")
            continue
        if cefr not in CEFR_LEVELS:
            skipped.append(f"{name!r} invalid cefr {cefr!r}")
            continue
        seen.add(name)
        rows.append((name, desc, example, cefr))

    lo = max(1, int(count * 0.8))
    if len(rows) < lo:
        detail = f"; skipped {skipped}" if skipped else ""
        raise ValueError(
            f"{source}: expected at least {count} lessons (accepted {lo}+), "
            f"got {len(rows)}{detail}"
        )
    if count >= 80:
        _assert_spread(rows, source=source)

    ordered = _sort_features(rows)
    return [
        (step, name, desc, example, cefr)
        for step, (name, desc, example, cefr) in enumerate(ordered, start=1)
    ]


_NAME_TOKEN_RE = re.compile(r"\d+|[a-z]+")
# Smaller = earlier. Unknown words fall through to alphabetical.
_SIMPLE_FIRST = {
    "overview": 0,
    "family": 0,
    "basic": 1,
    "simple": 2,
    "regular": 3,
    "infinitive": 5,
    "singular": 10,
    "sg": 10,
    "nominative": 10,
    "present": 10,
    "masculine": 10,
    "definite": 10,
    "first": 10,
    "1sg": 11,
    "2sg": 12,
    "3sg": 13,
    "accusative": 20,
    "dual": 20,
    "past": 20,
    "feminine": 20,
    "indefinite": 20,
    "second": 20,
    "genitive": 30,
    "plural": 30,
    "pl": 30,
    "future": 30,
    "neuter": 30,
    "third": 30,
    "1pl": 31,
    "2pl": 32,
    "3pl": 33,
    "dative": 40,
    "imperative": 40,
    "instrumental": 50,
    "irregular": 50,
    "conditional": 50,
    "locative": 60,
    "subjunctive": 60,
    "ablative": 70,
    "vocative": 80,
    "compound": 90,
    "advanced": 91,
}


def _token_sort_item(token: str) -> tuple[int, int, str]:
    if token.isdigit():
        return (0, int(token), "")
    rank = _SIMPLE_FIRST.get(token)
    if rank is not None:
        return (1, rank, token)
    return (2, 0, token)


def _name_sort_key(name: str) -> tuple[tuple[int, int, str], ...]:
    return tuple(_token_sort_item(t) for t in _NAME_TOKEN_RE.findall(name))


def _sort_features(
    rows: list[tuple[str, str, str, str]],
) -> list[tuple[str, str, str, str]]:
    cefr_rank = {level: i for i, level in enumerate(CEFR_LEVELS)}
    cat_rank = {cat: i for i, cat in enumerate(CATEGORY_ORDER)}

    def key(row: tuple[str, str, str, str]) -> tuple:
        name, _desc, _example, cefr = row
        category = name.split(".", 1)[0]
        return (
            cefr_rank.get(cefr, 99),
            cat_rank.get(category, 50),
            _name_sort_key(name),
            name,
        )

    return sorted(rows, key=key)


def _assert_spread(rows: list[tuple[str, str, str, str]], *, source: str) -> None:
    cefrs = {row[3] for row in rows}
    cats = {row[0].split(".", 1)[0] for row in rows}
    missing_cefr = [level for level in CEFR_LEVELS if level not in cefrs]
    if missing_cefr:
        raise ValueError(f"{source}: missing CEFR levels {missing_cefr}")
    core = {"phonology", "orthography", "morphology", "syntax", "pragmatics", "discourse"}
    missing_cats = sorted(core - cats)
    if missing_cats:
        raise ValueError(f"{source}: missing core categories {missing_cats}")
    intro_a1 = sum(
        1
        for row in rows
        if row[0].split(".", 1)[0] == "introduction" and row[3] == "A1"
    )
    if intro_a1 < 3:
        raise ValueError(
            f"{source}: need at least 3 A1 introduction lessons, got {intro_a1}"
        )
