import hashlib
import json
import uuid
from collections.abc import Mapping
from typing import Any


def canonical_request_hash(
    *,
    path_params: Mapping[str, str | int | uuid.UUID],
    body: Any,
    preconditions: Mapping[str, str | int] | None = None,
) -> str:
    canonical = {
        "path": {key: str(value) for key, value in sorted(path_params.items())},
        "body": body,
        "preconditions": dict(sorted((preconditions or {}).items())),
    }
    raw = json.dumps(canonical, sort_keys=True, separators=(",", ":"), default=str)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()
