#!/usr/bin/env python3
"""Build-time checks for Maneeo's Google Play release artifact."""

from __future__ import annotations

import argparse
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path


ANDROID = "{http://schemas.android.com/apk/res/android}"
EXPECTED_APPLICATION_ID = "com.maneeo.app"
EXPECTED_TARGET_SDK = 36
ALLOWED_RELEASE_PERMISSIONS = frozenset(
    {
        "android.permission.ACCESS_NETWORK_STATE",
        "android.permission.CAMERA",
        "android.permission.INTERNET",
        "android.permission.VIBRATE",
        "android.permission.WAKE_LOCK",
        "com.google.android.c2dm.permission.RECEIVE",
        "com.google.android.providers.gsf.permission.READ_GSERVICES",
        "com.maneeo.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
    }
)


class ReleaseValidationError(ValueError):
    """Raised when an artifact violates the checked-in Play contract."""


@dataclass(frozen=True)
class ManifestEvidence:
    application_id: str
    target_sdk: int
    permissions: frozenset[str]


def validate_manifest(path: Path) -> ManifestEvidence:
    root = ET.parse(path).getroot()
    application_id = root.get("package", "")
    uses_sdk = root.find("uses-sdk")
    target_sdk_text = (
        uses_sdk.get(f"{ANDROID}targetSdkVersion", "")
        if uses_sdk is not None
        else ""
    )
    try:
        target_sdk = int(target_sdk_text)
    except ValueError as error:
        raise ReleaseValidationError(
            f"invalid target SDK in merged manifest: {target_sdk_text!r}"
        ) from error
    permissions = frozenset(
        node.get(f"{ANDROID}name", "") for node in root.findall("uses-permission")
    )

    if application_id != EXPECTED_APPLICATION_ID:
        raise ReleaseValidationError(
            f"unexpected application ID: {application_id!r}; expected {EXPECTED_APPLICATION_ID!r}"
        )
    if target_sdk != EXPECTED_TARGET_SDK:
        raise ReleaseValidationError(
            f"unexpected target SDK: {target_sdk}; expected {EXPECTED_TARGET_SDK}"
        )
    unexpected = sorted(permissions - ALLOWED_RELEASE_PERMISSIONS)
    if unexpected:
        raise ReleaseValidationError(
            f"unexpected release permissions: {', '.join(unexpected)}"
        )

    return ManifestEvidence(
        application_id=application_id,
        target_sdk=target_sdk,
        permissions=permissions,
    )


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)
    manifest = subparsers.add_parser("validate-manifest")
    manifest.add_argument("path", type=Path)
    return parser


def main() -> int:
    args = _parser().parse_args()
    try:
        if args.command == "validate-manifest":
            evidence = validate_manifest(args.path)
            print(
                f"Play manifest valid: {evidence.application_id}, "
                f"targetSdk {evidence.target_sdk}, "
                f"{len(evidence.permissions)} permissions"
            )
    except (OSError, ET.ParseError, ReleaseValidationError) as error:
        print(f"Play release validation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
