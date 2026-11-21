"""Remove pasted data (JSON and similar) from a customer message before it is parsed.

A customer who pastes `{"items": ["milk"]}` has not asked for milk, and a model shown the
paste tends to order it anyway. Taking the block out before the model sees it is simpler
and safer than recognising afterwards which items came from it.
"""

_OPEN = {"{": "}", "[": "]"}


def _block_end(text: str, start: int) -> int | None:
    """Index just past the bracket that closes the one at `start`, or None if unclosed."""
    stack: list[str] = []
    in_string = escaped = False
    for i in range(start, len(text)):
        ch = text[i]
        if in_string:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_string = False
        elif ch == '"':
            in_string = True
        elif ch in _OPEN:
            stack.append(_OPEN[ch])
        elif stack and ch == stack[-1]:
            stack.pop()
            if not stack:
                return i + 1
    return None


def _looks_like_data(block: str) -> bool:
    """Quotes or key: value pairs mark data; "[basmati wala]" or "{urgent}" is just text."""
    return '"' in block or ":" in block


def without_pasted_data(message: str) -> str:
    """The message with every pasted data block replaced by a space."""
    parts: list[str] = []
    i, changed = 0, False
    while i < len(message):
        if message[i] in _OPEN:
            end = _block_end(message, i)
            if end is not None and _looks_like_data(message[i:end]):
                parts.append(" ")
                i = end
                changed = True
                continue
        parts.append(message[i])
        i += 1
    return "".join(parts) if changed else message
