import base64
import json
import os
import shutil
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

from tool.play_release import (
    ALLOWED_RELEASE_PERMISSIONS,
    BackupContract,
    BundleEvidence,
    ManifestEvidence,
    NativeLibrary,
    ReleaseValidationError,
    SignerEvidence,
    build_bundle,
    evidence_payload,
    parse_load_alignments,
    strip_failure_is_environmental,
    validate_api_base_url,
    validate_backup_rules,
    validate_bundle,
    validate_legal,
    validate_manifest,
)


ANDROID_NS = "http://schemas.android.com/apk/res/android"
APP_ROOT = Path(__file__).resolve().parent.parent
ANDROID_ROOT = APP_ROOT / "android"
GRADLE_USER_HOME = APP_ROOT.parent / ".tooling" / "gradle-home"


def _manifest_xml(
    *permissions: str,
    allow_backup: str | None = "false",
    full_backup_content: str | None = "false",
    data_extraction_rules: str | None = "@xml/data_extraction_rules",
) -> str:
    permission_nodes = "\n".join(
        f'    <uses-permission android:name="{permission}" />'
        for permission in permissions
    )
    application_attributes: list[str] = []
    if allow_backup is not None:
        application_attributes.append(f'android:allowBackup="{allow_backup}"')
    if full_backup_content is not None:
        application_attributes.append(
            f'android:fullBackupContent="{full_backup_content}"'
        )
    if data_extraction_rules is not None:
        application_attributes.append(
            f'android:dataExtractionRules="{data_extraction_rules}"'
        )
    return f"""\
<manifest xmlns:android="{ANDROID_NS}" package="com.maneeo.store" android:versionCode="1" android:versionName="1.0.0">
    <uses-sdk android:minSdkVersion="24" android:targetSdkVersion="36" />
{permission_nodes}
    <application {' '.join(application_attributes)} />
</manifest>
"""


def _backup_rules_xml(
    sections: tuple[str, ...] = ("cloud-backup", "device-transfer"),
    domains: tuple[str, ...] = ("root", "file", "database", "sharedpref"),
    include: bool = False,
) -> str:
    exclude_nodes = "\n".join(
        f'        <exclude domain="{domain}" path="." />' for domain in domains
    )
    include_nodes = '        <include domain="database" path="maneeo.db" />\n' if include else ""
    body = "\n".join(
        f"    <{section}>\n{include_nodes}{exclude_nodes}\n    </{section}>"
        for section in sections
    )
    return f"""\
<data-extraction-rules>
{body}
</data-extraction-rules>
"""


class ManifestValidationTest(unittest.TestCase):
    def _write_manifest(self, *permissions: str) -> Path:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "AndroidManifest.xml"
        path.write_text(_manifest_xml(*permissions), encoding="utf-8")
        return path

    def test_accepts_the_complete_release_permission_allowlist(self) -> None:
        path = self._write_manifest(*sorted(ALLOWED_RELEASE_PERMISSIONS))

        evidence = validate_manifest(path)

        self.assertEqual(evidence.application_id, "com.maneeo.store")
        self.assertEqual(evidence.target_sdk, 36)
        self.assertEqual(evidence.permissions, ALLOWED_RELEASE_PERMISSIONS)

    def test_rejects_a_permission_not_in_the_release_contract(self) -> None:
        path = self._write_manifest(
            *sorted(ALLOWED_RELEASE_PERMISSIONS),
            "android.permission.ACCESS_FINE_LOCATION",
        )

        with self.assertRaisesRegex(
            ReleaseValidationError,
            "unexpected release permissions: android.permission.ACCESS_FINE_LOCATION",
        ):
            validate_manifest(path)

    def test_rejects_unused_camera_and_legacy_storage_permissions(self) -> None:
        forbidden = (
            "android.permission.RECORD_AUDIO",
            "android.permission.READ_EXTERNAL_STORAGE",
            "android.permission.WRITE_EXTERNAL_STORAGE",
        )
        for permission in forbidden:
            with self.subTest(permission=permission):
                path = self._write_manifest(
                    *sorted(ALLOWED_RELEASE_PERMISSIONS),
                    permission,
                )

                with self.assertRaisesRegex(
                    ReleaseValidationError,
                    f"unexpected release permissions: {permission}",
                ):
                    validate_manifest(path)


class BackupContractTest(unittest.TestCase):
    def _write_manifest(self, **kwargs: object) -> Path:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "AndroidManifest.xml"
        path.write_text(
            _manifest_xml(*sorted(ALLOWED_RELEASE_PERMISSIONS), **kwargs),
            encoding="utf-8",
        )
        return path

    def _write_backup_rules(self, **kwargs: object) -> Path:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "data_extraction_rules.xml"
        path.write_text(_backup_rules_xml(**kwargs), encoding="utf-8")
        return path

    def test_accepts_the_checked_in_backup_contract(self) -> None:
        evidence = validate_manifest(self._write_manifest())

        self.assertEqual(evidence.backup.allow_backup, "false")
        self.assertEqual(evidence.backup.full_backup_content, "false")
        self.assertEqual(
            evidence.backup.data_extraction_rules, "@xml/data_extraction_rules"
        )

    def test_rejects_a_manifest_that_allows_backup(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "must disable Android backup"
        ):
            validate_manifest(self._write_manifest(allow_backup="true"))

    def test_rejects_a_manifest_without_the_backup_attribute(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "must disable Android backup"
        ):
            validate_manifest(self._write_manifest(allow_backup=None))

    def test_rejects_a_manifest_without_legacy_backup_disable(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "must set android:fullBackupContent"
        ):
            validate_manifest(self._write_manifest(full_backup_content=None))

    def test_rejects_a_manifest_without_data_extraction_rules(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "must declare android:dataExtractionRules"
        ):
            validate_manifest(self._write_manifest(data_extraction_rules=None))

    def test_rejects_an_unexpected_data_extraction_rules_resource(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "unexpected data extraction rules resource"
        ):
            validate_manifest(
                self._write_manifest(data_extraction_rules="@xml/other_rules")
            )

    def test_accepts_a_linked_numeric_data_extraction_rules_reference(self) -> None:
        evidence = validate_manifest(
            self._write_manifest(data_extraction_rules="@0x7f130000")
        )

        self.assertEqual(evidence.backup.data_extraction_rules, "@0x7f130000")

    def test_backup_rules_exclude_every_required_domain(self) -> None:
        validate_backup_rules(self._write_backup_rules())

    def test_backup_rules_require_both_transfer_sections(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "missing <device-transfer>"
        ):
            validate_backup_rules(self._write_backup_rules(sections=("cloud-backup",)))

    def test_backup_rules_reject_inclusion(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "must not <include> data"
        ):
            validate_backup_rules(self._write_backup_rules(include=True))

    def test_backup_rules_require_each_domain(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "do not exclude database"
        ):
            validate_backup_rules(
                self._write_backup_rules(
                    domains=("root", "file", "sharedpref"),
                )
            )


class CheckedInAndroidContractTest(unittest.TestCase):
    """Guards the real source files, not just synthetic fixtures."""

    def test_source_manifest_disables_backup(self) -> None:
        manifest = ANDROID_ROOT / "app" / "src" / "main" / "AndroidManifest.xml"

        root = ET.parse(manifest).getroot()
        application = root.find("application")
        self.assertIsNotNone(application)
        self.assertEqual(
            application.get("{http://schemas.android.com/apk/res/android}allowBackup"),
            "false",
        )
        self.assertEqual(
            application.get(
                "{http://schemas.android.com/apk/res/android}fullBackupContent"
            ),
            "false",
        )
        self.assertEqual(
            application.get(
                "{http://schemas.android.com/apk/res/android}dataExtractionRules"
            ),
            "@xml/data_extraction_rules",
        )

    def test_checked_in_extraction_rules_exclude_all_data(self) -> None:
        rules = (
            ANDROID_ROOT
            / "app"
            / "src"
            / "main"
            / "res"
            / "xml"
            / "data_extraction_rules.xml"
        )

        validate_backup_rules(rules)


class LoadAlignmentParsingTest(unittest.TestCase):
    def test_extracts_every_load_segment_alignment(self) -> None:
        output = """\
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg  Align
  LOAD           0x000000 0x0000000000000000 0x0000000000000000 0x0012d4 0x0012d4 R E 0x4000
  LOAD           0x0012d4 0x00000000000012d4 0x00000000000012d4 0x0001a0 0x0001a0 RW  0x4000
  DYNAMIC        0x0012e0 0x00000000000012e0 0x00000000000012e0 0x0001d0 0x0001d0 RW  0x8
"""
        self.assertEqual(parse_load_alignments(output), (0x4000, 0x4000))

    def test_rejects_output_without_a_load_segment(self) -> None:
        with self.assertRaisesRegex(ReleaseValidationError, "no LOAD segments"):
            parse_load_alignments("  DYNAMIC 0x0 0x0 0x0 0x1 0x1 RW 0x8")


@unittest.skipUnless(
    shutil.which("jarsigner") and shutil.which("keytool"),
    "jarsigner and keytool are required to validate signed bundles",
)
class BundleValidationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._directory = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls._directory.cleanup)
        cls.upload_keystore = cls._keystore(
            "upload.jks", "CN=Maneeo Test Upload, O=Maneeo, C=IN"
        )
        cls.debug_keystore = cls._keystore(
            "debug.jks", "CN=Android Debug, O=Android, C=US"
        )

    @classmethod
    def _keystore(cls, name: str, distinguished_name: str) -> Path:
        path = Path(cls._directory.name) / name
        subprocess.run(
            [
                "keytool",
                "-genkeypair",
                "-keystore",
                str(path),
                "-storetype",
                "PKCS12",
                "-storepass",
                "changeit",
                "-keypass",
                "changeit",
                "-alias",
                "upload",
                "-dname",
                distinguished_name,
                "-keyalg",
                "RSA",
                "-keysize",
                "2048",
                "-validity",
                "3650",
                "-noprompt",
            ],
            check=True,
            capture_output=True,
            text=True,
        )
        return path

    def _manifest(self, **kwargs: object) -> Path:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "AndroidManifest.xml"
        path.write_text(
            _manifest_xml(*sorted(ALLOWED_RELEASE_PERMISSIONS), **kwargs),
            encoding="utf-8",
        )
        return path

    def _bundle(
        self,
        *,
        omit: tuple[str, ...] = (),
        abis: tuple[str, ...] = ("arm64-v8a",),
        manifest_payload: bytes = b"com.maneeo.store\x001.0.0\x00",
        keystore: Path | None = None,
    ) -> Path:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "app-release.aab"
        entries = {
            "BundleConfig.pb": b"\x08\x01",
            "base/manifest/AndroidManifest.xml": manifest_payload,
            "base/dex/classes.dex": b"dex\n035\x00",
        }
        with zipfile.ZipFile(path, "w") as archive:
            for name, payload in entries.items():
                if name not in omit:
                    archive.writestr(name, payload)
            for abi in abis:
                archive.writestr(f"base/lib/{abi}/libapp.so", b"\x7fELF\x02\x01\x01")
        signer = keystore or self.upload_keystore
        subprocess.run(
            [
                "jarsigner",
                "-keystore",
                str(signer),
                "-storepass",
                "changeit",
                "-keypass",
                "changeit",
                str(path),
                "upload",
            ],
            check=True,
            capture_output=True,
            text=True,
        )
        return path

    def _aligned(self, *values: int) -> object:
        return patch(
            "tool.play_release._read_elf_load_alignments",
            return_value=values or (0x4000, 0x4000),
        )

    def test_accepts_a_signed_64_bit_bundle(self) -> None:
        with self._aligned():
            evidence = validate_bundle(self._bundle())

        self.assertEqual(evidence.abis, ("arm64-v8a",))
        self.assertEqual(len(evidence.sha256), 64)
        self.assertGreater(evidence.size_bytes, 0)
        self.assertEqual(
            evidence.signer.sha256,
            evidence.signer.sha256.lower().replace(":", ""),
        )

    def test_accepts_a_bundle_that_matches_the_merged_manifest(self) -> None:
        with self._aligned():
            evidence = validate_bundle(self._bundle(), self._manifest())

        self.assertEqual(evidence.abis, ("arm64-v8a",))

    def test_rejects_a_file_that_is_not_an_archive(self) -> None:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "app-release.aab"
        path.write_bytes(b"not a zip")

        with self.assertRaisesRegex(
            ReleaseValidationError, "not a readable AAB archive"
        ):
            validate_bundle(path)

    def test_rejects_a_bundle_without_bundle_config(self) -> None:
        path = self._bundle(omit=("BundleConfig.pb",))

        with self.assertRaisesRegex(
            ReleaseValidationError, "missing required entries: BundleConfig.pb"
        ):
            validate_bundle(path)

    def test_rejects_a_bundle_without_arm64_libraries(self) -> None:
        path = self._bundle(abis=("x86",))

        with self.assertRaisesRegex(
            ReleaseValidationError, "missing arm64-v8a native libraries"
        ):
            validate_bundle(path)

    def test_rejects_a_bundle_without_native_libraries(self) -> None:
        path = self._bundle(abis=())

        with self.assertRaisesRegex(
            ReleaseValidationError, "contains no native libraries"
        ):
            validate_bundle(path)

    def test_rejects_native_libraries_aligned_to_four_kb_pages(self) -> None:
        path = self._bundle()

        with self._aligned(0x1000, 0x1000):
            with self.assertRaisesRegex(
                ReleaseValidationError, "not 16 KB page aligned"
            ):
                validate_bundle(path)

    def test_rejects_a_debug_signed_bundle(self) -> None:
        path = self._bundle(keystore=self.debug_keystore)

        with self._aligned():
            with self.assertRaisesRegex(
                ReleaseValidationError, "signed with the Android debug key"
            ):
                validate_bundle(path)

    def test_rejects_an_unsigned_bundle(self) -> None:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "app-release.aab"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("BundleConfig.pb", b"\x08\x01")
            archive.writestr("base/manifest/AndroidManifest.xml", b"com.maneeo.store")
            archive.writestr("base/dex/classes.dex", b"dex\n035\x00")
            archive.writestr("base/lib/arm64-v8a/libapp.so", b"\x7fELF")

        with self._aligned():
            with self.assertRaisesRegex(
                ReleaseValidationError, "not signed with a valid JAR signature"
            ):
                validate_bundle(path)

    def test_rejects_a_bundle_built_for_another_application(self) -> None:
        path = self._bundle(manifest_payload=b"com.example.other\x009.9.9\x00")

        with self.assertRaisesRegex(
            ReleaseValidationError, "does not contain the expected 'com.maneeo.store'"
        ):
            validate_bundle(path, self._manifest())

    def test_rejects_a_bundle_with_a_different_version(self) -> None:
        path = self._bundle(manifest_payload=b"com.maneeo.store\x009.9.9\x00")

        with self.assertRaisesRegex(
            ReleaseValidationError, "does not contain the expected '1.0.0'"
        ):
            validate_bundle(path, self._manifest())


class ReleaseEvidenceTest(unittest.TestCase):
    def test_evidence_records_alignment_without_secrets(self) -> None:
        manifest = ManifestEvidence(
            application_id="com.maneeo.store",
            version_code=1,
            version_name="1.0.0",
            min_sdk=24,
            target_sdk=36,
            permissions=ALLOWED_RELEASE_PERMISSIONS,
            backup=BackupContract("false", "false", "@xml/data_extraction_rules"),
        )
        bundle = BundleEvidence(
            path=Path("/tmp/app-release.aab"),
            sha256="a" * 64,
            size_bytes=1234,
            abis=("arm64-v8a",),
            native_libraries=(
                NativeLibrary("arm64-v8a", "libapp.so", (0x4000, 0x4000)),
            ),
            signer=SignerEvidence("CN=Maneeo Upload", "b" * 64),
        )

        payload = evidence_payload(
            "https://api.maneeo.example",
            manifest,
            bundle,
            generated_at=datetime(2026, 10, 29, tzinfo=timezone.utc),
        )
        text = json.dumps(payload, sort_keys=True)

        self.assertEqual(payload["generated_at"], "2026-10-29T00:00:00+00:00")
        self.assertTrue(payload["sixteen_kb_aligned"])
        self.assertEqual(payload["bundle"]["sha256"], "a" * 64)
        for secret in (
            "changeit",
            "storePassword",
            "keyPassword",
            "key.properties",
            "upload.jks",
        ):
            self.assertNotIn(secret, text)

    def test_evidence_flags_four_kb_alignment(self) -> None:
        manifest = ManifestEvidence(
            application_id="com.maneeo.store",
            version_code=1,
            version_name="1.0.0",
            min_sdk=24,
            target_sdk=36,
            permissions=frozenset(),
            backup=BackupContract("false", "false", "@xml/data_extraction_rules"),
        )
        bundle = BundleEvidence(
            path=Path("/tmp/app-release.aab"),
            sha256="a" * 64,
            size_bytes=1,
            abis=("arm64-v8a",),
            native_libraries=(
                NativeLibrary("arm64-v8a", "libapp.so", (0x1000,)),
            ),
            signer=SignerEvidence("CN=Maneeo Upload", "b" * 64),
        )

        payload = evidence_payload("https://api.maneeo.example", manifest, bundle)

        self.assertFalse(payload["sixteen_kb_aligned"])


class ApiBaseUrlTest(unittest.TestCase):
    def test_accepts_https(self) -> None:
        self.assertEqual(
            validate_api_base_url(" https://api.maneeo.in/ "),
            "https://api.maneeo.in/",
        )

    def test_rejects_http(self) -> None:
        with self.assertRaisesRegex(ReleaseValidationError, "requires an HTTPS"):
            validate_api_base_url("http://api.maneeo.in")

    def test_rejects_a_hostless_url(self) -> None:
        with self.assertRaisesRegex(ReleaseValidationError, "requires an HTTPS"):
            validate_api_base_url("https://")


class LegalValidationTest(unittest.TestCase):
    def _files(
        self, policy: str, email: str = "grievance@maneeo.in"
    ) -> tuple[Path, Path]:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        policy_path = directory / "privacy_policy.md"
        details_path = directory / "legal_details.dart"
        policy_path.write_text(policy, encoding="utf-8")
        details_path.write_text(
            f"library;\n\nconst legalGrievanceEmail = '{email}';\n",
            encoding="utf-8",
        )
        return policy_path, details_path

    def test_accepts_a_resolved_policy(self) -> None:
        validate_legal(
            *self._files("# Privacy Policy\nContact: grievance@maneeo.in\n")
        )

    def test_rejects_remaining_placeholders(self) -> None:
        policy = (
            "# Privacy Policy\n"
            "Last updated: [DATE]\n"
            "Registered address: [REGISTERED ADDRESS]\n"
            "Contact: grievance@maneeo.in\n"
        )

        with self.assertRaisesRegex(
            ReleaseValidationError, r"placeholders: \[DATE\], \[REGISTERED ADDRESS\]"
        ):
            validate_legal(*self._files(policy))

    def test_rejects_a_placeholder_email(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "email is still a placeholder"
        ):
            validate_legal(
                *self._files(
                    "# Privacy Policy\nContact: privacy@example.com\n",
                    email="privacy@example.com",
                )
            )

    def test_rejects_an_email_missing_from_the_policy(self) -> None:
        with self.assertRaisesRegex(
            ReleaseValidationError, "does not appear in the privacy policy"
        ):
            validate_legal(
                *self._files(
                    "# Privacy Policy\nContact: other@maneeo.in\n",
                    email="grievance@maneeo.in",
                )
            )

    def test_rejects_missing_email_constant(self) -> None:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        policy = directory / "privacy_policy.md"
        details = directory / "legal_details.dart"
        policy.write_text("# Privacy Policy\nContact: x@maneeo.in\n", encoding="utf-8")
        details.write_text("library;\n", encoding="utf-8")

        with self.assertRaisesRegex(
            ReleaseValidationError, "do not define a legalGrievanceEmail"
        ):
            validate_legal(policy, details)


class StripFailureFallbackTest(unittest.TestCase):
    """Flutter reports a strip failure when it cannot find apkanalyzer."""

    _OUTPUT = (
        "Release app bundle failed to strip debug symbols from native libraries.\n"
        "Please run flutter doctor and ensure that the Android toolchain does not\n"
        "report any issues."
    )

    def _bundle(self, symbols: tuple[str, ...]) -> Path:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "app-release.aab"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("BundleConfig.pb", b"\x08\x01")
            for symbol in symbols:
                archive.writestr(
                    "BUNDLE-METADATA/com.android.tools.build.debugsymbols/"
                    f"arm64-v8a/{symbol}.sym",
                    b"",
                )
        return path

    def test_accepts_a_fresh_bundle_that_carries_debug_symbols(self) -> None:
        path = self._bundle(("libflutter.so", "libapp.so"))

        self.assertTrue(strip_failure_is_environmental(self._OUTPUT, path))

    def test_rejects_a_bundle_without_debug_symbols(self) -> None:
        path = self._bundle(("libflutter.so",))

        self.assertFalse(strip_failure_is_environmental(self._OUTPUT, path))

    def test_rejects_a_missing_bundle(self) -> None:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))

        self.assertFalse(
            strip_failure_is_environmental(
                self._OUTPUT, directory / "app-release.aab"
            )
        )

    def test_ignores_unrelated_build_failures(self) -> None:
        path = self._bundle(("libflutter.so", "libapp.so"))

        self.assertFalse(
            strip_failure_is_environmental(
                "Gradle task bundleRelease failed with exit code 1", path
            )
        )


class BundleBuildTest(unittest.TestCase):
    def test_build_refuses_without_upload_key_properties(self) -> None:
        app_root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        (app_root / "android").mkdir()

        with self.assertRaisesRegex(
            ReleaseValidationError, "create the upload keystore first"
        ):
            build_bundle("https://api.maneeo.in", app_root=app_root)


class GradlePlayBundleContractTest(unittest.TestCase):
    def _gradle(
        self,
        task: str,
        api_base_url: str | None = None,
        signing_properties: Path | None = None,
    ) -> subprocess.CompletedProcess[str]:
        command = ["./gradlew", task, "--dry-run", "--console=plain"]
        if api_base_url is not None:
            dart_define = base64.b64encode(
                f"API_BASE_URL={api_base_url}".encode("utf-8")
            ).decode("ascii")
            command.append(f"-Pdart-defines={dart_define}")
        if signing_properties is not None:
            command.append(
                f"-PmaneeoKeyPropertiesFile={signing_properties.resolve()}"
            )
        environment = os.environ.copy()
        environment["GRADLE_USER_HOME"] = str(GRADLE_USER_HOME)
        return subprocess.run(
            command,
            cwd=ANDROID_ROOT,
            env=environment,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )

    def test_bundle_rejects_a_missing_api_base_url(self) -> None:
        result = self._gradle(":app:bundleRelease")

        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(
            "Play bundle requires --dart-define=API_BASE_URL=https://...",
            result.stdout,
        )

    def test_bundle_rejects_a_non_https_api_base_url(self) -> None:
        result = self._gradle(":app:bundleRelease", "http://api.example.test")

        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(
            "Play bundle requires an HTTPS API_BASE_URL; got http://api.example.test",
            result.stdout,
        )

    def test_bundle_rejects_missing_upload_signing(self) -> None:
        result = self._gradle(":app:bundleRelease", "https://api.example.test")

        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(
            "Play bundle requires android/key.properties and an upload keystore",
            result.stdout,
        )

    def test_bundle_rejects_incomplete_upload_signing_properties(self) -> None:
        directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        properties = directory / "key.properties"
        properties.write_text("storeFile=/missing/upload-keystore.jks\n", encoding="utf-8")

        result = self._gradle(
            ":app:bundleRelease",
            "https://api.example.test",
            properties,
        )

        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(
            "Play bundle signing configuration is missing: keyAlias, keyPassword, storePassword",
            result.stdout,
        )

    def test_assemble_release_keeps_the_local_debug_signing_fallback(self) -> None:
        result = self._gradle(":app:assembleRelease")

        self.assertEqual(result.returncode, 0, result.stdout)


if __name__ == "__main__":
    unittest.main()
