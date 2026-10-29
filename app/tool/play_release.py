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
EXPECTED_DATA_EXTRACTION_RULES = "@xml/data_extraction_rules"
# Domains that must all be excluded: root, app files, the Drift database, and
# shared preferences. Device-protected and external storage are also excluded in
# the checked-in rules but are not required by this contract.
REQUIRED_BACKUP_DOMAINS = frozenset({"root", "file", "database", "sharedpref"})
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
class BackupContract:
    allow_backup: str | None
    full_backup_content: str | None
    data_extraction_rules: str | None


@dataclass(frozen=True)
class ManifestEvidence:
    application_id: str
    target_sdk: int
    permissions: frozenset[str]
    backup: BackupContract


def _is_false(value: str | None) -> bool:
    return value is not None and value.strip().lower() == "false"


def _validate_backup_attributes(backup: BackupContract) -> None:
    if not _is_false(backup.allow_backup):
        raise ReleaseValidationError(
            "release manifest must disable Android backup: "
            f"android:allowBackup={backup.allow_backup!r}"
        )
    if not _is_false(backup.full_backup_content):
        raise ReleaseValidationError(
            "release manifest must set android:fullBackupContent=\"false\": "
            f"got {backup.full_backup_content!r}"
        )
    rules = backup.data_extraction_rules
    if not rules:
        raise ReleaseValidationError(
            "release manifest must declare android:dataExtractionRules"
        )
    # The merged manifest keeps the symbolic reference; a linked manifest may
    # carry the numeric resource id instead, which is accepted here.
    if rules.startswith("@xml/") and rules != EXPECTED_DATA_EXTRACTION_RULES:
        raise ReleaseValidationError(
            f"unexpected data extraction rules resource: {rules!r}"
        )


def validate_backup_rules(path: Path) -> None:
    """Reject extraction rules that would let local shop data leave the device."""
    root = ET.parse(path).getroot()
    if root.tag != "data-extraction-rules":
        raise ReleaseValidationError(
            f"unexpected backup rules root element: {root.tag!r}"
        )
    for section in ("cloud-backup", "device-transfer"):
        node = root.find(section)
        if node is None:
            raise ReleaseValidationError(
                f"data extraction rules are missing <{section}>"
            )
        if node.findall("include"):
            raise ReleaseValidationError(
                f"data extraction rules must not <include> data in <{section}>"
            )
        domains = {
            exclude.get("domain", "")
            for exclude in node.findall("exclude")
        }
        missing = sorted(REQUIRED_BACKUP_DOMAINS - domains)
        if missing:
            raise ReleaseValidationError(
                f"data extraction rules do not exclude {', '.join(missing)} "
                f"in <{section}>"
            )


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
    application = root.find("application")
    if application is None:
        raise ReleaseValidationError("merged manifest has no <application> element")
    backup = BackupContract(
        allow_backup=application.get(f"{ANDROID}allowBackup"),
        full_backup_content=application.get(f"{ANDROID}fullBackupContent"),
        data_extraction_rules=application.get(f"{ANDROID}dataExtractionRules"),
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
    _validate_backup_attributes(backup)

    return ManifestEvidence(
        application_id=application_id,
        target_sdk=target_sdk,
        permissions=permissions,
        backup=backup,
    )


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)
    manifest = subparsers.add_parser("validate-manifest")
    manifest.add_argument("path", type=Path)
    backup_rules = subparsers.add_parser("validate-backup-rules")
    backup_rules.add_argument("path", type=Path)
    return parser


def main() -> int:
    args = _parser().parse_args()
    try:
        if args.command == "validate-manifest":
            evidence = validate_manifest(args.path)
            print(
                f"Play manifest valid: {evidence.application_id}, "
                f"targetSdk {evidence.target_sdk}, "
                f"{len(evidence.permissions)} permissions, backup disabled"
            )
        elif args.command == "validate-backup-rules":
            validate_backup_rules(args.path)
            print("Play backup rules valid: cloud backup and transfer excluded")
    except (OSError, ET.ParseError, ReleaseValidationError) as error:
        print(f"Play release validation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
