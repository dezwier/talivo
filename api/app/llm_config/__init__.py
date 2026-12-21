"""Read the versioned prompt sources once at service import. No file I/O per card."""

from pathlib import Path
from typing import Any

import yaml


class _Loader(yaml.SafeLoader):
    def construct_mapping(self, node, deep=False):
        result = super().construct_mapping(node, deep=deep)
        if len(result) != len(node.value):
            raise ValueError(f"Duplicate key in LLM config at {node.start_mark}")
        if any(not isinstance(key, str) for key in result):
            raise ValueError(f"Quote non-string YAML keys at {node.start_mark}")
        return result


def load_config(name: str) -> dict[str, Any]:
    with Path(__file__).with_name(f"{name}.yaml").open(encoding="utf-8") as source:
        config = yaml.load(source, Loader=_Loader)
    if not isinstance(config, dict) or not config:
        raise ValueError(f"Expected a mapping in {name}.yaml")
    return config


LANGUAGE_CODE_TO_NAME = load_config("languages")
