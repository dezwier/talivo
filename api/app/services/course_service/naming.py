"""
Names of catalog bits are dotted: category.topic.bit.
"""


def card_category(name: str) -> str:
    """The first segment of a bit name."""
    return name.split(".")[0]


def card_topic(name: str) -> str:
    """The first two segments of a bit name."""
    return ".".join(name.split(".")[:2])
