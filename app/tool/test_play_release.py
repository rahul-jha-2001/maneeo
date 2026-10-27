import base64
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from tool.play_release import (
    ALLOWED_RELEASE_PERMISSIONS,
    ReleaseValidationError,
    validate_manifest,
)


ANDROID_NS = "http://schemas.android.com/apk/res/android"
APP_ROOT = Path(__file__).resolve().parent.parent
ANDROID_ROOT = APP_ROOT / "android"
GRADLE_USER_HOME = APP_ROOT.parent / ".tooling" / "gradle-home"


def _manifest_xml(*permissions: str) -> str:
    permission_nodes = "\n".join(
        f'    <uses-permission android:name="{permission}" />'
        for permission in permissions
    )
    return f"""\
<manifest xmlns:android="{ANDROID_NS}" package="com.maneeo.app">
    <uses-sdk android:minSdkVersion="24" android:targetSdkVersion="36" />
{permission_nodes}
    <application android:versionCode="1" android:versionName="1.0.0" />
</manifest>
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
