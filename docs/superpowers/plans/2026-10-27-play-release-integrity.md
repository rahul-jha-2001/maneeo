# Play Release Integrity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce a least-privilege, fail-closed Google Play Android App Bundle path without breaking the documented local `flutter run --release` workflow.

**Architecture:** The source manifest explicitly removes unused permissions contributed by the camera plugin, while an artifact validator checks the merged release manifest and built AAB against a checked-in contract. Gradle continues to allow debug-signed local release execution, but any `bundleRelease` request requires complete upload-key configuration and an HTTPS `API_BASE_URL`. A canonical tool builds and validates the Play bundle, then writes non-secret evidence under the ignored build directory.

**Tech Stack:** Flutter 3.47, Android Gradle Plugin/Kotlin DSL, Python 3 standard library, Android manifest merger, `jarsigner`, `readelf`.

**Spec:** `docs/compliance/TODO-COMPLIANCE.md` §§2.2, 5, and 7, together with `docs/compliance/android-release-signing.md` and `docs/mobile/firebase-identity-migration.md`.

## Global Constraints

- Android application ID remains exactly `com.maneeo.app`.
- Target SDK remains API 36.
- Local `flutter run --release` may continue to use debug signing when `android/key.properties` is absent.
- A Play-bound `bundleRelease` must never use the debug key and must require an HTTPS `API_BASE_URL`.
- Allowed release permissions are explicit and artifact-tested; microphone and legacy external-storage permissions are forbidden.
- Signing secrets and keystores remain outside version control; generated evidence belongs under `store/app/build/`.
- Existing Firebase Android registration is complete; upload and Play App Signing SHA registration remains an external Console step.
- Documentation lives only under `docs/`.

## Review Focus

- A camera-plugin upgrade must fail validation if it reintroduces `RECORD_AUDIO`, `READ_EXTERNAL_STORAGE`, or `WRITE_EXTERNAL_STORAGE`.
- `flutter run --release` without `key.properties` must retain the documented local-development fallback.
- `flutter build appbundle --release` without complete upload signing must fail before producing a misleading artifact.
- A missing, malformed, or non-HTTPS `API_BASE_URL` must fail the Play bundle path before the app can reach a launch-time crash.
- A bundle containing an unexpected permission, no arm64 library, an invalid signature, or a native library below 16 KB alignment must fail validation with a specific message.

---

### Task 1: Enforce the merged-manifest permission contract

**Files:**
- Modify: `store/app/android/app/src/main/AndroidManifest.xml`
- Create: `store/app/tool/play_release.py`
- Create: `store/app/tool/test_play_release.py`

**Interfaces:**
- Produces: `validate_manifest(path: Path) -> ManifestEvidence`
- Produces: `ALLOWED_RELEASE_PERMISSIONS: frozenset[str]`

- [ ] **Step 1: Write failing manifest-contract tests**

Add tests proving that `validate_manifest` accepts only the expected merged permissions, reports unexpected permissions, and specifically rejects microphone and legacy storage permissions.

- [x] **Step 2: Run the focused tests and verify RED**

Run: `python3 -m unittest tool/test_play_release.py -v`

Expected: FAIL because `tool.play_release` does not exist.

- [ ] **Step 3: Implement the minimal manifest validator**

Parse the actual merged XML manifest with `xml.etree.ElementTree`, return package/SDK/permission evidence, and fail on any permission outside the checked-in allowlist.

- [ ] **Step 4: Verify the validator tests pass**

Run: `python3 -m unittest tool/test_play_release.py -v`

Expected: PASS.

- [ ] **Step 5: Add manifest-merger removals for unused camera permissions**

Declare the tools namespace and remove `android.permission.RECORD_AUDIO`, `android.permission.READ_EXTERNAL_STORAGE`, and `android.permission.WRITE_EXTERNAL_STORAGE` contributed by `camera_android_camerax`.

- [ ] **Step 6: Regenerate and validate the release manifest**

Run: `cd android && ./gradlew processReleaseMainManifest`

Run: `python3 tool/play_release.py validate-manifest build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml`

Expected: PASS with no microphone or legacy-storage permission.

### Task 2: Make Play bundle creation fail closed

**Files:**
- Modify: `store/app/android/app/build.gradle.kts`
- Modify: `store/app/tool/test_play_release.py`
- Modify: `docs/compliance/android-release-signing.md`

**Interfaces:**
- Consumes: Gradle `dart-defines` project property emitted by Flutter.
- Produces: a `bundleRelease` precondition requiring complete release signing and `API_BASE_URL=https://...`.

- [ ] **Step 1: Add failing subprocess contract tests**

Add tests that invoke the Gradle configuration in a credential-free fixture/environment and assert `bundleRelease` rejects absent signing and absent/non-HTTPS API URLs while `assembleRelease` retains the local fallback.

- [ ] **Step 2: Run the focused tests and verify RED**

Run: `python3 -m unittest tool/test_play_release.py -v`

Expected: FAIL because the current Gradle configuration accepts a debug-signed bundle and does not inspect the release API define.

- [ ] **Step 3: Implement bundle-only Gradle preconditions**

Detect release bundle tasks, decode the comma-separated Base64 Dart defines, require a complete `key.properties`/keystore, and require an HTTPS `API_BASE_URL`. Keep debug signing only for non-bundle local release tasks.

- [ ] **Step 4: Verify Gradle contract tests pass**

Run: `python3 -m unittest tool/test_play_release.py -v`

Expected: PASS.

- [ ] **Step 5: Update the signing guide**

Document the distinction between local release execution and Play bundle creation, the required `--dart-define`, and the exact failure behavior.

### Task 3: Build and validate one canonical Play artifact

**Files:**
- Modify: `store/app/tool/play_release.py`
- Modify: `store/app/tool/test_play_release.py`
- Modify: `docs/compliance/TODO-COMPLIANCE.md`

**Interfaces:**
- Produces: CLI `python3 tool/play_release.py build --api-base-url <https-url>`.
- Produces: CLI `python3 tool/play_release.py validate-bundle <path.aab>`.
- Produces: `store/app/build/play-release/evidence.json` containing no secrets.
- Done: verified against a real arm64/armeabi-v7a/x86_64 bundle (all 64-bit
  libraries at `0x4000`/`0x10000` LOAD alignment). `bundletool` is not
  required. Flutter's own AAB check reports a false strip failure when
  `cmdline-tools` is not laid out as `cmdline-tools/latest`; that specific
  failure is accepted only when the bundle carries `libflutter.so.sym` and
  `libapp.so.sym`.

- [x] **Step 1: Add failing artifact-validator tests**

Use temporary ZIP/ELF fixtures to prove the validator rejects a missing/invalid AAB, invalid JAR signature, missing arm64 libraries, and native LOAD alignment below `0x4000`; prove evidence output excludes signing secrets and includes application ID, target SDK, version, permissions, ABIs, alignment, and signature status.

- [ ] **Step 2: Run the focused tests and verify RED**

Run: `python3 -m unittest tool/test_play_release.py -v`

Expected: FAIL because bundle validation and build orchestration do not exist.

- [x] **Step 3: Implement artifact inspection and evidence output**

Use standard-library ZIP/XML/JSON/subprocess support plus `jarsigner` and `readelf`; invoke the repository-pinned Flutter SDK when `flutter` is not on `PATH`.

- [x] **Step 4: Verify the focused tests pass**

Run: `python3 -m unittest tool/test_play_release.py -v`

Expected: PASS.

- [x] **Step 5: Update the live compliance tracker**

Correct Android Firebase registration status, add the merged-permission and canonical-artifact gates, and leave credential/Console tasks unchecked.

### Task 4: Verify the slice and refresh the knowledge graph

**Files:**
- Modify: `graphify-out/`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: current automated evidence for the branch.

- [ ] **Step 1: Run focused release-contract tests**

Run: `cd app && python3 -m unittest tool/test_play_release.py -v`

- [ ] **Step 2: Run Flutter static and automated gates**

Run: `cd app && ../.tooling/flutter/bin/flutter analyze`

Run: `cd app && ../.tooling/flutter/bin/flutter test`

- [ ] **Step 3: Run repository diff checks**

Run: `git diff --check`

- [ ] **Step 4: Refresh Graphify**

Run: `graphify update .`

- [ ] **Step 5: Record remaining external blockers**

Report that a production AAB cannot be completed until the upload keystore, production HTTPS API URL, Play App Signing enrolment, and Firebase signing fingerprints exist.
