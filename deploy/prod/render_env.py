#!/usr/bin/env python3
"""Render backend.env and compose.env from the production Secret Manager JSON payload.

Standard library only; must remain compatible with Python 3.11 (Debian 12).
Usage: python3 render_env.py <out_dir>  (reads JSON object from stdin)
"""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import NoReturn

ALLOWED_KEYS = (
    "DATABASE_URL",
    "FIREBASE_PROJECT_ID",
    "BOT_ENABLED",
    "PUBLIC_BASE_URL",
    "META_APP_ID",
    "META_ES_CONFIG_ID",
    "WHATSAPP_OWNER_PAUSE_MINUTES",
    "WHATSAPP_GRAPH_VERSION",
    "WHATSAPP_KEK_CURRENT",
    "WHATSAPP_KEK_KEYS",
    "WHATSAPP_APP_SECRET",
    "WHATSAPP_VERIFY_TOKEN",
    "BOT_INBOUND_TOKEN",
    "SARVAM_API_KEY",
    "DUMP_DATABASE_URL",
)
ALLOWED_KEY_SET = frozenset(ALLOWED_KEYS)
REQUIRED_KEYS = ("DATABASE_URL", "FIREBASE_PROJECT_ID")
# Used only by the nightly dump job, never passed to the application containers.
NON_APP_KEYS = frozenset({"DUMP_DATABASE_URL"})

BACKEND_ENV_DEFAULTS = (
    ("ENVIRONMENT", "production"),
    ("CORS_ORIGINS", "[]"),
)
COMPOSE_ENV_LINES = (
    ("API_HOST", "api.maneeo.shop"),
    ("FRONTEND_HOST", "maneeo.shop"),
    ("PHARMA_HOST", "pharma.maneeo.shop"),
    ("ROBOTS_TAG", ""),
)


def _fail(message: str) -> NoReturn:
    print(message, file=sys.stderr)
    sys.exit(2)


def _validate_and_normalise(raw: str) -> dict[str, str]:
    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        _fail("Secret payload is not valid JSON")

    if not isinstance(data, dict):
        _fail("Secret payload root must be a JSON object")

    for key in data:
        if key not in ALLOWED_KEY_SET:
            _fail(f"Unknown key in secret payload: {key}")

    normalised: dict[str, str] = {}
    for key in ALLOWED_KEYS:
        if key not in data:
            continue
        value = data[key]
        if key == "BOT_ENABLED" and isinstance(value, bool):
            text = "true" if value else "false"
        elif isinstance(value, str):
            text = value
        else:
            _fail(f"Key must be a string: {key}")

        if any(char in text for char in ("\r", "\n", "\0")):
            _fail(f"Key must fit on one line without null bytes: {key}")

        normalised[key] = text

    for key in REQUIRED_KEYS:
        if not normalised.get(key, "").strip():
            _fail(f"Missing or empty required key: {key}")

    return normalised


def _write_private(path: Path, content: str) -> None:
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            fd = -1
            handle.write(content)
    finally:
        if fd >= 0:
            os.close(fd)


def main(argv: list[str]) -> None:
    if len(argv) != 2:
        _fail("Usage: render_env.py <out_dir>")

    out_dir = Path(argv[1])
    if not out_dir.is_dir():
        _fail("Output directory does not exist")

    values = _validate_and_normalise(sys.stdin.read())

    backend_lines = list(BACKEND_ENV_DEFAULTS)
    for key in ALLOWED_KEYS:
        if key in values and key not in NON_APP_KEYS:
            backend_lines.append((key, values[key]))

    _write_private(
        out_dir / "backend.env",
        "".join(f"{key}={value}\n" for key, value in backend_lines),
    )
    _write_private(
        out_dir / "compose.env",
        "".join(f"{key}={value}\n" for key, value in COMPOSE_ENV_LINES),
    )


if __name__ == "__main__":
    main(sys.argv)
