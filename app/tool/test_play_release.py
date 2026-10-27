import tempfile
import unittest
from pathlib import Path

from tool.play_release import (
    ALLOWED_RELEASE_PERMISSIONS,
    ReleaseValidationError,
    validate_manifest,
)


ANDROID_NS = "http://schemas.android.com/apk/res/android"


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


if __name__ == "__main__":
    unittest.main()
