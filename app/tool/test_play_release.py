import base64
import os
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

from tool.play_release import (
    ALLOWED_RELEASE_PERMISSIONS,
    ReleaseValidationError,
    validate_backup_rules,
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
    application_attributes = [
        'android:versionCode="1"',
        'android:versionName="1.0.0"',
    ]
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
<manifest xmlns:android="{ANDROID_NS}" package="com.maneeo.app">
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

        self.assertEqual(evidence.application_id, "com.maneeo.app")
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
