def escape_like(value: str) -> str:
    """Escape user text so it can never act as a LIKE/ILIKE wildcard.

    Backslashes are escaped first so the escaping added for ``%`` and ``_`` is
    not itself reinterpreted. Pair this with ``escape="\\"`` on the comparison.
    """
    return value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
