#!/usr/bin/env python3
"""Build-time checks for Maneeo's Google Play release artifact.

Three contracts are enforced here, all checked against real build output
rather than intent:

* the merged manifest keeps the reviewed identity, SDK level, permission
  allowlist and backup settings;
* the App Bundle is a real, correctly signed, 64-bit, 16 KB-page-aligned
  artifact that contains the same identity;
* the legal placeholders are gone before an artifact is published.

Nothing in this module reads or prints signing secrets.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlparse


APP_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_BUNDLE_PATH = Path("build/app/outputs/bundle/release/app-release.aab")
DEFAULT_EVIDENCE_PATH = Path("build/play-release/evidence.json")
DEFAULT_KEY_PROPERTIES = Path("android/key.properties")
DEFAULT_PRIVACY_POLICY = Path("assets/legal/privacy_policy.md")
DEFAULT_LEGAL_DETAILS = Path("lib/features/legal/legal_details.dart")
GRADLE_USER_HOME = APP_ROOT.parent / ".tooling" / "gradle-home"
# The Flutter SDK lives in the repository root's .tooling (shared by every
# product); store/.tooling is the older per-product location.
BUNDLED_FLUTTER_CANDIDATES = (
    APP_ROOT.parent.parent / ".tooling" / "flutter" / "bin" / "flutter",
    APP_ROOT.parent / ".tooling" / "flutter" / "bin" / "flutter",
)

ANDROID = "{http://schemas.android.com/apk/res/android}"
EXPECTED_APPLICATION_ID = "com.maneeo.store"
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
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.VIBRATE",
        "android.permission.WAKE_LOCK",
        "com.google.android.c2dm.permission.RECEIVE",
        "com.google.android.providers.gsf.permission.READ_GSERVICES",
        "com.maneeo.store.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
    }
)

REQUIRED_BUNDLE_ENTRIES = (
    "BundleConfig.pb",
    "base/manifest/AndroidManifest.xml",
    "base/dex/classes.dex",
)
REQUIRED_ABI = "arm64-v8a"
SIXTY_FOUR_BIT_ABIS = frozenset({"arm64-v8a", "x86_64"})
# Android 15+ devices with 16 KB pages refuse to load ELF files whose LOAD
# segments are aligned to the older 4 KB boundary.
MIN_LOAD_ALIGNMENT = 0x4000
DEBUG_SIGNER_SUBJECT = "CN=Android Debug"
# Flutter's own post-build check shells out to apkanalyzer, which it only finds
# when cmdline-tools is laid out as cmdline-tools/latest. Without that it reports
# a strip failure even for a correctly stripped bundle.
STRIP_FAILURE_MARKER = "failed to strip debug symbols"
LEGAL_PLACEHOLDER = re.compile(r"\[[A-Z][A-Z0-9 _/-]*\]")
LEGAL_EMAIL_CONSTANT = re.compile(
    r"const\s+legalGrievanceEmail\s*=\s*'([^']*)';"
)
PLACEHOLDER_EMAIL_DOMAIN = "example.com"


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
    version_code: int
    version_name: str
    min_sdk: int
    target_sdk: int
    permissions: frozenset[str]
    backup: BackupContract


@dataclass(frozen=True)
class NativeLibrary:
    abi: str
    name: str
    load_alignments: tuple[int, ...]


@dataclass(frozen=True)
class SignerEvidence:
    subject: str
    sha256: str


@dataclass(frozen=True)
class BundleEvidence:
    path: Path
    sha256: str
    size_bytes: int
    abis: tuple[str, ...]
    native_libraries: tuple[NativeLibrary, ...]
    signer: SignerEvidence


@dataclass(frozen=True)
class BuildResult:
    api_base_url: str
    manifest: ManifestEvidence
    bundle: BundleEvidence
    evidence_path: Path


def _tail(text: str, limit: int = 600) -> str:
    cleaned = text.strip()
    return cleaned if len(cleaned) <= limit else "..." + cleaned[-limit:]


def _run(command: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        command,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )


def _require_tool(name: str) -> str:
    tool = shutil.which(name)
    if tool is None:
        raise ReleaseValidationError(
            f"{name} is required to validate the Play bundle but is not on PATH"
        )
    return tool


def _parse_int(value: str, label: str) -> int:
    try:
        return int(value)
    except ValueError as error:
        raise ReleaseValidationError(
            f"invalid {label} in merged manifest: {value!r}"
        ) from error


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
    version_name = root.get(f"{ANDROID}versionName", "")
    version_code = _parse_int(
        root.get(f"{ANDROID}versionCode", ""), "version code"
    )
    uses_sdk = root.find("uses-sdk")
    if uses_sdk is None:
        raise ReleaseValidationError("merged manifest has no <uses-sdk> element")
    min_sdk = _parse_int(
        uses_sdk.get(f"{ANDROID}minSdkVersion", ""), "minimum SDK"
    )
    target_sdk = _parse_int(
        uses_sdk.get(f"{ANDROID}targetSdkVersion", ""), "target SDK"
    )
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
    if not version_name:
        raise ReleaseValidationError("merged manifest is missing versionName")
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
        version_code=version_code,
        version_name=version_name,
        min_sdk=min_sdk,
        target_sdk=target_sdk,
        permissions=permissions,
        backup=backup,
    )


def parse_load_alignments(readelf_output: str) -> tuple[int, ...]:
    """Extract the alignment of every LOAD segment from `readelf -lW` output."""
    alignments: list[int] = []
    for line in readelf_output.splitlines():
        fields = line.split()
        if len(fields) < 2 or fields[0] != "LOAD":
            continue
        try:
            alignments.append(int(fields[-1], 16))
        except ValueError as error:
            raise ReleaseValidationError(
                f"unexpected ELF LOAD alignment: {fields[-1]!r}"
            ) from error
    if not alignments:
        raise ReleaseValidationError(
            "ELF file has no LOAD segments; cannot verify 16 KB page alignment"
        )
    return tuple(alignments)


def _read_elf_load_alignments(path: Path) -> tuple[int, ...]:
    readelf = _require_tool("readelf")
    result = _run([readelf, "-lW", str(path)])
    if result.returncode != 0:
        raise ReleaseValidationError(
            f"could not read ELF headers from {path.name}: {_tail(result.stdout)}"
        )
    return parse_load_alignments(result.stdout)


def _verify_signature(path: Path) -> SignerEvidence:
    jarsigner = _require_tool("jarsigner")
    keytool = _require_tool("keytool")
    verify = _run([jarsigner, "-verify", str(path)])
    if verify.returncode != 0 or "jar verified" not in verify.stdout:
        raise ReleaseValidationError(
            "bundle is not signed with a valid JAR signature: "
            + _tail(verify.stdout)
        )
    printed = _run([keytool, "-printcert", "-jarfile", str(path)])
    if printed.returncode != 0:
        raise ReleaseValidationError(
            "could not read the bundle signing certificate: "
            + _tail(printed.stdout)
        )
    owners = list(re.finditer(r"^\s*Owner:\s*(.+)$", printed.stdout, re.MULTILINE))
    digests = list(
        re.finditer(
            r"^\s*SHA256:\s*([0-9A-Fa-f:]+)\s*$", printed.stdout, re.MULTILINE
        )
    )
    for owner in owners:
        following = [digest for digest in digests if digest.start() > owner.start()]
        if following:
            subject = owner.group(1).strip()
            sha256 = following[0].group(1).replace(":", "").lower()
            break
    else:
        raise ReleaseValidationError(
            "could not parse the bundle signing certificate: "
            + _tail(printed.stdout)
        )
    if DEBUG_SIGNER_SUBJECT in subject:
        raise ReleaseValidationError(
            "bundle is signed with the Android debug key and is not publishable"
        )
    return SignerEvidence(subject=subject, sha256=sha256)


def _open_bundle(path: Path) -> zipfile.ZipFile:
    try:
        return zipfile.ZipFile(path)
    except (OSError, zipfile.BadZipFile) as error:
        raise ReleaseValidationError(
            f"bundle is not a readable AAB archive: {error}"
        ) from error


def _require_entries(
    archive: zipfile.ZipFile, names: tuple[str, ...]
) -> None:
    present = set(archive.namelist())
    missing = [name for name in names if name not in present]
    if missing:
        raise ReleaseValidationError(
            f"bundle is missing required entries: {', '.join(missing)}"
        )


def _assert_bundle_manifest_identity(
    archive: zipfile.ZipFile, manifest: ManifestEvidence | None
) -> None:
    payload = archive.read("base/manifest/AndroidManifest.xml")
    if not payload:
        raise ReleaseValidationError("bundle manifest is empty")
    if manifest is None:
        return
    # The AAB manifest is protobuf, not XML. Its string pool still stores the
    # package and version as UTF-8, so a missing value proves the bundle was
    # built from a different manifest than the one being validated.
    expected = (manifest.application_id, manifest.version_name)
    missing = [value for value in expected if value.encode("utf-8") not in payload]
    if missing:
        raise ReleaseValidationError(
            "bundle manifest does not contain the expected "
            + ", ".join(repr(value) for value in missing)
        )


def _native_libraries(
    archive: zipfile.ZipFile, extract_root: Path
) -> tuple[NativeLibrary, ...]:
    names = [
        name
        for name in archive.namelist()
        if name.startswith("base/lib/") and name.endswith(".so")
    ]
    if not names:
        raise ReleaseValidationError("bundle contains no native libraries")
    abis = {name.split("/")[2] for name in names}
    if REQUIRED_ABI not in abis:
        raise ReleaseValidationError(
            f"bundle is missing {REQUIRED_ABI} native libraries; "
            f"found {', '.join(sorted(abis)) or 'none'}"
        )
    libraries: list[NativeLibrary] = []
    for name in sorted(names):
        abi = name.split("/")[2]
        alignments: tuple[int, ...] = ()
        if abi in SIXTY_FOUR_BIT_ABIS:
            target = extract_root / abi / Path(name).name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(archive.read(name))
            alignments = _read_elf_load_alignments(target)
            smallest = min(alignments)
            if smallest < MIN_LOAD_ALIGNMENT:
                raise ReleaseValidationError(
                    f"{name} is not 16 KB page aligned "
                    f"(LOAD alignment 0x{smallest:x}, need 0x{MIN_LOAD_ALIGNMENT:x}); "
                    "Android 15+ 16 KB devices will refuse to load it"
                )
        libraries.append(
            NativeLibrary(abi=abi, name=Path(name).name, load_alignments=alignments)
        )
    return tuple(libraries)


def _has_native_debug_symbols(bundle: Path) -> bool:
    """The condition Flutter's apkanalyzer check is looking for, read directly."""
    with _open_bundle(bundle) as archive:
        names = archive.namelist()
    for library in ("libflutter.so", "libapp.so"):
        if not any(
            name.endswith(f"/{library}.sym") or name.endswith(f"/{library}.dbg")
            for name in names
        ):
            return False
    return True


def strip_failure_is_environmental(output: str, bundle: Path) -> bool:
    """True when Flutter's AAB check failed but the artifact is still sound.

    Flutter throws after Gradle has already packaged and signed the bundle when
    it cannot find apkanalyzer. Accept that only if the bundle really does carry
    the native debug symbols the check demands.
    """
    if STRIP_FAILURE_MARKER not in output:
        return False
    if not bundle.is_file():
        return False
    return _has_native_debug_symbols(bundle)


def validate_legal(policy: Path, details: Path) -> None:
    """Refuse to publish a policy that is still a template.

    The policy ships as an asset and is also hosted publicly, so a leftover
    placeholder is visible to every reviewer and user. The grievance address is
    duplicated in Dart for the account-deletion screen; it must resolve and
    match the policy.
    """
    text = policy.read_text(encoding="utf-8")
    placeholders = sorted(set(LEGAL_PLACEHOLDER.findall(text)))
    if placeholders:
        raise ReleaseValidationError(
            "privacy policy still contains placeholders: "
            + ", ".join(placeholders)
        )
    match = LEGAL_EMAIL_CONSTANT.search(details.read_text(encoding="utf-8"))
    if match is None:
        raise ReleaseValidationError(
            "legal details do not define a legalGrievanceEmail constant"
        )
    email = match.group(1).strip()
    if not email or PLACEHOLDER_EMAIL_DOMAIN in email or "[" in email:
        raise ReleaseValidationError(
            f"legal grievance email is still a placeholder: {email!r}"
        )
    if email not in text:
        raise ReleaseValidationError(
            f"legal grievance email {email!r} does not appear in the privacy policy"
        )


def validate_bundle(
    path: Path, merged_manifest: Path | None = None
) -> BundleEvidence:
    if not path.is_file():
        raise ReleaseValidationError(f"bundle does not exist: {path}")
    manifest = validate_manifest(merged_manifest) if merged_manifest else None
    with _open_bundle(path) as archive:
        _require_entries(archive, REQUIRED_BUNDLE_ENTRIES)
        _assert_bundle_manifest_identity(archive, manifest)
        with tempfile.TemporaryDirectory() as directory:
            libraries = _native_libraries(archive, Path(directory))
    signer = _verify_signature(path)
    return BundleEvidence(
        path=path,
        sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
        size_bytes=path.stat().st_size,
        abis=tuple(sorted({library.abi for library in libraries})),
        native_libraries=libraries,
        signer=signer,
    )


def validate_api_base_url(api_base_url: str) -> str:
    value = api_base_url.strip()
    parsed = urlparse(value)
    if not value.startswith("https://") or not parsed.hostname:
        raise ReleaseValidationError(
            f"Play bundle requires an HTTPS API_BASE_URL with a host; got {api_base_url!r}"
        )
    return value


def _find_merged_manifest(app_root: Path) -> Path:
    candidates = sorted(
        (app_root / "build" / "app" / "intermediates" / "merged_manifest" / "release")
        .glob("*/AndroidManifest.xml")
    )
    preferred = [
        path for path in candidates if "processReleaseMainManifest" in path.parts
    ]
    if preferred:
        return preferred[0]
    if candidates:
        return candidates[0]
    raise ReleaseValidationError(
        "could not find the merged release manifest; run the bundle build first"
    )


def evidence_payload(
    api_base_url: str,
    manifest: ManifestEvidence,
    bundle: BundleEvidence,
    generated_at: datetime | None = None,
) -> dict[str, object]:
    """Summarise a validated release for the Play evidence pack.

    Contains no keystore paths, aliases or passwords.
    """
    moment = generated_at or datetime.now(timezone.utc)
    return {
        "generated_at": moment.isoformat(),
        "api_base_url": api_base_url,
        "application_id": manifest.application_id,
        "version_code": manifest.version_code,
        "version_name": manifest.version_name,
        "min_sdk": manifest.min_sdk,
        "target_sdk": manifest.target_sdk,
        "permissions": sorted(manifest.permissions),
        "backup_disabled": True,
        "bundle": {
            "file": bundle.path.name,
            "sha256": bundle.sha256,
            "size_bytes": bundle.size_bytes,
        },
        "signer": {
            "subject": bundle.signer.subject,
            "sha256": bundle.signer.sha256,
        },
        "abis": list(bundle.abis),
        "native_libraries": [
            {
                "abi": library.abi,
                "name": library.name,
                "load_alignments": [
                    hex(alignment) for alignment in library.load_alignments
                ],
            }
            for library in bundle.native_libraries
        ],
        "sixteen_kb_aligned": all(
            min(library.load_alignments) >= MIN_LOAD_ALIGNMENT
            for library in bundle.native_libraries
            if library.load_alignments
        ),
    }


def write_evidence(payload: dict[str, object], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )


def build_bundle(
    api_base_url: str,
    *,
    flutter: str | None = None,
    app_root: Path = APP_ROOT,
    output: Path | None = None,
    evidence: Path | None = None,
) -> BuildResult:
    api_base_url = validate_api_base_url(api_base_url)
    key_properties = app_root / DEFAULT_KEY_PROPERTIES
    if not key_properties.is_file():
        raise ReleaseValidationError(
            f"missing {key_properties}; create the upload keystore first "
            "(see docs/compliance/android-release-signing.md)"
        )
    validate_legal(
        app_root / DEFAULT_PRIVACY_POLICY,
        app_root / DEFAULT_LEGAL_DETAILS,
    )
    flutter_command = flutter or (
        next((str(path) for path in BUNDLED_FLUTTER_CANDIDATES if path.is_file()), "flutter")
    )
    flutter_bin = shutil.which(flutter_command)
    if flutter_bin is None:
        raise ReleaseValidationError(
            f"Flutter executable not found: {flutter_command}"
        )
    environment = os.environ.copy()
    if "GRADLE_USER_HOME" not in environment and GRADLE_USER_HOME.is_dir():
        environment["GRADLE_USER_HOME"] = str(GRADLE_USER_HOME)
    bundle_path = output or (app_root / DEFAULT_BUNDLE_PATH)
    build = subprocess.run(
        [
            flutter_bin,
            "build",
            "appbundle",
            "--release",
            f"--dart-define=API_BASE_URL={api_base_url}",
        ],
        cwd=app_root,
        env=environment,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )
    if build.returncode != 0:
        if not strip_failure_is_environmental(build.stdout, bundle_path):
            raise ReleaseValidationError(
                "flutter build appbundle failed:\n" + _tail(build.stdout, 2000)
            )
        print(
            "warning: Flutter could not run its own AAB debug-symbol check "
            "(Android cmdline-tools must be laid out as cmdline-tools/latest); "
            "the native debug symbols were verified directly from the bundle.\n"
            "Fix the Android SDK layout so `flutter doctor` is clean before "
            "publishing.",
            file=sys.stderr,
        )
    if not bundle_path.is_file():
        raise ReleaseValidationError(
            f"flutter build appbundle did not produce {bundle_path}"
        )
    manifest = validate_manifest(_find_merged_manifest(app_root))
    bundle = validate_bundle(bundle_path, _find_merged_manifest(app_root))
    evidence_path = evidence or (app_root / DEFAULT_EVIDENCE_PATH)
    write_evidence(
        evidence_payload(api_base_url, manifest, bundle), evidence_path
    )
    return BuildResult(
        api_base_url=api_base_url,
        manifest=manifest,
        bundle=bundle,
        evidence_path=evidence_path,
    )


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)

    manifest = subparsers.add_parser("validate-manifest")
    manifest.add_argument("path", type=Path)

    backup_rules = subparsers.add_parser("validate-backup-rules")
    backup_rules.add_argument("path", type=Path)

    legal = subparsers.add_parser("validate-legal")
    legal.add_argument("--policy", type=Path, default=APP_ROOT / DEFAULT_PRIVACY_POLICY)
    legal.add_argument("--details", type=Path, default=APP_ROOT / DEFAULT_LEGAL_DETAILS)

    bundle = subparsers.add_parser("validate-bundle")
    bundle.add_argument("path", type=Path)
    bundle.add_argument(
        "--merged-manifest",
        type=Path,
        help="merged release manifest to cross-check identity against",
    )
    bundle.add_argument(
        "--evidence",
        type=Path,
        help="write the evidence JSON here (requires --merged-manifest)",
    )

    build = subparsers.add_parser("build")
    build.add_argument("--api-base-url", required=True)
    build.add_argument(
        "--flutter",
        default=None,
        help="Flutter executable (defaults to the repository SDK)",
    )
    build.add_argument(
        "--output",
        type=Path,
        help="expected AAB path (defaults to the Flutter release output)",
    )
    build.add_argument(
        "--evidence",
        type=Path,
        help="evidence JSON path (defaults to build/play-release/evidence.json)",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = _parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "validate-manifest":
            evidence = validate_manifest(args.path)
            print(
                f"Play manifest valid: {evidence.application_id} "
                f"{evidence.version_name} ({evidence.version_code}), "
                f"minSdk {evidence.min_sdk}, targetSdk {evidence.target_sdk}, "
                f"{len(evidence.permissions)} permissions, backup disabled"
            )
        elif args.command == "validate-backup-rules":
            validate_backup_rules(args.path)
            print("Play backup rules valid: cloud backup and transfer excluded")
        elif args.command == "validate-legal":
            validate_legal(args.policy, args.details)
            print("Play legal details valid: no placeholders remain")
        elif args.command == "validate-bundle":
            if args.evidence is not None and args.merged_manifest is None:
                parser.error("--evidence requires --merged-manifest")
            evidence = validate_bundle(args.path, args.merged_manifest)
            if args.evidence is not None:
                manifest = validate_manifest(args.merged_manifest)
                write_evidence(
                    evidence_payload("", manifest, evidence), args.evidence
                )
            print(
                f"Play bundle valid: {evidence.path.name}, "
                f"{evidence.size_bytes} bytes, "
                f"ABIs {', '.join(evidence.abis)}, "
                f"signer {evidence.signer.sha256[:16]}..."
            )
        elif args.command == "build":
            result = build_bundle(
                args.api_base_url,
                flutter=args.flutter,
                output=args.output,
                evidence=args.evidence,
            )
            print(
                f"Play bundle built: {result.bundle.path} "
                f"(sha256 {result.bundle.sha256[:16]}...)\n"
                f"Evidence: {result.evidence_path}"
            )
    except (OSError, ET.ParseError, ReleaseValidationError) as error:
        print(f"Play release validation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
