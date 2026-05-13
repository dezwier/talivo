"""Private helpers shared across admin analytics submodules."""


def first_scalar_column(row: object) -> str:
    """Return the first column of a single-column query row as ``str``.

    Single-column ``select(...)`` may yield plain ``str`` or a Row/tuple
    depending on driver; ``row[0]`` on a ``str`` would slice off a single
    character. Keep this guard in one place.
    """
    if row is None:
        return ""
    if isinstance(row, str):
        return row
    if isinstance(row, (tuple, list)):
        if not row:
            return ""
        return str(row[0])
    return str(row[0])
