# TODO — Google Play Release Compliance

> **Live tracker.** Supersedes the snapshot checklist in §6 of
> [the compliance audit](./2026-10-16-google-play-india-compliance.md); the audit remains the evidence and source record.
> **Goal:** a Play-ready Android release of the Flutter app in `app/`, compliant for Indian users.
> **Last updated:** 2026-10-29

Conventions:

- `[x]` done and verified · `[ ]` outstanding
- 🔒 **irreversible** after the first production release — decide before submission #1
- 📵 no code needed (Play Console, Firebase Console, legal, business)
- `§n.n` refers to a section of the [audit](./2026-10-16-google-play-india-compliance.md)

---

## 0. Already done and verified

| Item | Evidence |
|---|---|
| `targetSdk` 36 meets the 31 Aug 2026 deadline | `store/app/android/app/build.gradle.kts:31` (§5.1) |
| HTTPS-only API in release builds | `store/app/lib/core/config/app_config.dart:13-24` (§5.1) |
| No high-risk permissions → no Permissions Declaration Form | `store/app/android/app/src/main/AndroidManifest.xml:2-5` (§5.1) |
| No third-party analytics/crash SDKs | `store/app/pubspec.yaml` (§5.1) |
| Release signing wired to `key.properties` | `build.gradle.kts`; `key.properties.example` tracked (§5.2) |
| In-app privacy policy, reachable before sign-in and from Profile | `features/legal/` (§5.2) |
| Prominent camera disclosure before the system prompt | `features/scanner/presentation/camera_disclosure_gate.dart` (§5.2) |
| Self-serve account deletion (in-app + backend) | `DELETE /api/v1/auth/me`; `features/legal/presentation/account_deletion_page.dart` (§5.4) |
| Profile page hosting the account actions | `features/profile/presentation/profile_page.dart` |
| Tests green | backend 321 passed / 2 skipped; Flutter 839 passed; `flutter analyze`, `ruff`, `mypy` clean |

---

## 1. Decisions to make first 🔒

These gate everything else; two of them cannot be undone after the first production release.

- [x] 🔒 Store-facing app name: **Maneeo**
- [x] 🔒 Final **`applicationId`**: `com.maneeo.store` (changed from `com.maneeo.app` on 2026-12-30, before the first upload; future apps follow as `com.maneeo.pharma`, `com.maneeo.colony`). It becomes permanent with the first Play upload
- [x] 📵 Play account type: **Personal for the initial release**. Complete the personal-account closed-testing and production-access requirements in §3.3
- [x] Reviewer access approach: **Firebase test phone number with a fixed 6-digit verification code** (§4). Keep the number and code out of source control; configure them in Firebase and provide them through Play Console App access
- [x] Seed a reusable **Demo Shop** for Play reviewers and broader product, barcode-scanning, billing, and inventory testing
- [x] Demo account protection: **not protected** — the seed API recreates the shop on demand. A deleted account gets a new Firebase UID, so allowlisting the new UID and re-seeding restores a populated shop ([runbook](./demo-shop-runbook.md))
- [ ] Settle the **legal entity details** for the policy: company legal name, registered address, grievance email

---

## 2. Build work (in-repo)

### 2.1 Identity 🔒

- [x] `namespace` and `applicationId` in `store/app/android/app/build.gradle.kts:26,36`
- [x] `android:label` in `store/app/android/app/src/main/AndroidManifest.xml:7`
- [x] `package` + directory of `store/app/android/app/src/main/kotlin/com/maneeo/app/MainActivity.kt`
- [x] 📵 Register the **Android** app (`com.maneeo.store`, Firebase app `1:860224627639:android:3dcfaf2a9fcdedf90d7e32`) in Firebase and check in matching Android/Flutter configuration — see [`../mobile/firebase-identity-migration.md`](../mobile/firebase-identity-migration.md)
- [ ] 📵 Register the **iOS** app in the Maneeo Firebase project and regenerate its configuration (not required for the Android Play submission)
- [ ] 📵 Add the **Play App Signing** SHA-1 and SHA-256 to the Firebase project. With Play App Signing, Google re-signs the bundle, so phone auth's app verification checks Play's certificate, not the local upload key. Omitting this makes phone auth fail in production — with the same symptom as a broken test number

### 2.2 Release build

- [ ] Generate the upload keystore and `android/key.properties` ([`android-release-signing.md`](./android-release-signing.md))
- [ ] Enrol in **Play App Signing**
- [x] Release AABs are built and validated by `store/app/tool/play_release.py` — `build` enforces a non-empty HTTPS `API_BASE_URL`, then `validate-bundle` checks the required entries, arm64 libraries, 16 KB `LOAD` alignment of every 64-bit native library, the JAR signature (rejecting the Android debug key), and the package/version against the merged manifest, and writes a secret-free `build/play-release/evidence.json`
- [ ] Fix the Android SDK layout on the build machine — `cmdline-tools` is installed at `cmdline-tools/bin`, so Flutter cannot find `apkanalyzer` and reports a false *"failed to strip debug symbols"* error even though the bundle carries `libflutter.so.sym`/`libapp.so.sym`; `flutter doctor` is not clean until it is installed as `cmdline-tools/latest`

### 2.3 Reviewer access and demo data

- [x] Protected `POST /api/v1/demo-store/seed` endpoint creates a deterministic Demo Shop only for an explicitly allowlisted Firebase UID; disabled by default
- [x] Seed the reviewer as the Demo Shop owner without changing the database schema
- [x] Make seeding re-runnable for the same intact Demo Shop; the fixture contains 38 products, 27 product images, inventory states, and 5 sample bills
- [x] Production operator runbook: sign the reviewer in once, then run `python -m src.admin seed-demo <uid>` on the API server and check the counts (the HTTP seed endpoint remains as an alternative) — [`demo-shop-runbook.md`](./demo-shop-runbook.md)
- [x] Note the constraints the app already imposes on a test number: **`+91` + exactly 10 digits**, **6-digit code**, no real SMS sent (§4) — pinned by three regression tests and written up in [`reviewer-access.md`](./reviewer-access.md)

### 2.4 Android backup and device transfer

- [x] Exclude local shop data from Android backup and device transfer — `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `@xml/data_extraction_rules` exclude `root`, `file`, `database`, `sharedpref`, `external` and device-protected storage in both the `cloud-backup` and `device-transfer` sections
- [x] Enforce it in the release contract — `validate-manifest` requires all three attributes and `validate-backup-rules` rejects any `<include>` or missing domain; 49 release-contract tests pass, and the real merged manifest plus the aapt-packaged rules validate

### 2.5 DPDP consent and data (§3.1)

- [ ] **Consent capture at onboarding** — plain-language notice, affirmative consent before collection, a stored consent artefact (version + timestamp), and a withdrawal path. No consent surface exists today
- [ ] Replace the placeholder privacy contact (`privacy@example.com` in `account_deletion_page.dart`)
- [ ] Retention, erasure and grievance process for account **and customer** data
- [ ] Customer-record retention/erasure workflow — the deletion endpoint erases the *app user* only; shop-held customer records (names, phones, udhaar balances) are untouched (§5.4)
- [ ] Plan for the consent notice in the 22 Eighth-Schedule languages (§3.1)
- [ ] Harden the **Firebase deletion residual gap**: `delete_user` runs after the DB commit, best-effort, and a failure is logged but not surfaced (§5.4) — monitor the log line, or make the purge reconcilable

### 2.6 Privacy policy

- [x] Single source for the grievance address — `store/app/lib/features/legal/legal_details.dart` feeds the account-deletion screen, and `validate-legal` fails the build if it disagrees with the policy or is still a placeholder
- [ ] Fill the placeholders in `store/app/assets/legal/privacy_policy.md`: `[DATE]`, `[APP NAME]`, `[COMPANY LEGAL NAME]`, `[REGISTERED ADDRESS]`, `[GRIEVANCE EMAIL]`, `[PROVIDER DETAILS]` — `python3 tool/play_release.py validate-legal` currently refuses with all six
- [ ] 📵 Host the policy at a public **HTTPS URL**
- [ ] 📵 Link that URL in the Play Console listing **and** keep the in-app copy in sync

---

## 3. Google Play Console + Firebase configuration 📵

### 3.1 Account (§1)

- [ ] Enable 2-Step Verification on the Google account
- [ ] Prepare government photo ID + proof of address issued within 90 days; make the legal name/address match exactly across ID, address proof, payments profile and card
- [ ] Register, pay US$25, complete identity verification and device verification

### 3.2 Store listing and declarations (§4)

- [ ] Create the app and upload an Android App Bundle
- [x] **Data safety answers** derived from the release code — [`data-safety.md`](./data-safety.md); four judgment calls still need a decision
- [ ] 📵 **Enter the Data safety form** in Console to match [`data-safety.md`](./data-safety.md) (phone, name, user and installation IDs, photos, third-party customer data, financial info; ML Kit and the barcode scanner run on-device and are not off-device collection)
- [ ] **Content rating** questionnaire, **target audience**, **ads** declaration
- [ ] Privacy policy URL
- [ ] **Account deletion URL** — Play requires the deletion route declared in Console alongside the in-app path (§5.3)
- [ ] **Sign-in details** (App content → App access): provide the test number and code, and use the *"Any other instructions"* field to flag the one-time-password login — Play names OTP as a case for that field
- [ ] Firebase Console → Authentication → Phone → **add the test number** (`+91` + 10 digits) with its 6-digit code, and put both in the Console instructions (limit: 10 numbers; must be fictional/unused)
- [ ] **On-device release test**: confirm the test number completes sign-in in a release build with app verification enabled (no reCAPTCHA dead-end) — the one path the Firebase docs do not explicitly cover

### 3.3 Testing gate (§1)

- [ ] If publishing from a **personal** account: recruit 12 testers, keep them opted in for **14 continuous days**, then apply for production access. The clock starts when the 12th tester opts in; a tester dropping resets it. Uploading a new build does *not* reset it
- [ ] 📵 **DLT/TRAI registration** (Principal Entity, sender ID, content template) if OTP SMS is ever sent to Indian numbers in production (§3.2)

---

## 4. India legal (§3)

- [ ] Counsel review of the privacy policy
- [ ] Processor agreements: Firebase/Google, hosting, image pipeline
- [ ] CERT-In: 180-day log retention, 6-hour incident-reporting path, NTP-synced clocks
- [ ] Breach-notification runbook
- [ ] Grievance officer / response timelines for data-principal rights
- [ ] GST position confirmed before monetization

---

## 5. Pre-submission verification gate

- [ ] Full suites green: backend + Flutter, `flutter analyze`, `ruff`, `mypy`
- [ ] Release AAB built with the real `API_BASE_URL` and `android/key.properties` — the validator is ready, but neither exists yet
- [ ] Archive the `validate-bundle` evidence: arm64 + 16 KB alignment, signer SHA-256 matching Play App Signing, permissions, and version
- [ ] Keep the per-device download under Play's 200 MB limit — the current arm64 base module is ~119 MiB, of which `assets/models/dinov2-small.onnx` alone is 78 MiB compressed
- [ ] 🔒 Identity is final (name + `applicationId`) and Firebase has been re-registered for it
- [ ] Reviewer walkthrough performed end-to-end: fresh install → test number → lands in the Demo Shop → can ring up a bill → delete-account behaves as designed
- [ ] Every 🔒 and §1 decision is closed

---

## 6. Post-launch / deferrable

- [ ] Re-check API-level targets annually (next deadline **31 Aug 2027**)
- [ ] Android Developer Verification (device-level) — India expected **2027**; matters only if APKs are distributed outside Play
- [ ] Monitor the Firebase purge log line and reconcile survivors

---

## 7. Traps that break things silently

| Trap | Why it bites |
|---|---|
| `google-services.json` pins `package_name` | The identity rename needs a Firebase re-registration, not just a code edit |
| Play App Signing certificate ≠ local upload key | Phone auth fails in production if Firebase holds only the local SHA |
| Missing/non-HTTPS `API_BASE_URL` | Release build throws at launch — the reviewer sees a crash before any screen |
| Reviewer can tap **Delete account** | Erases the demo account and its Firebase user; the next sign-in is a fresh empty user. Re-seed per submission, or protect the uid |
| Test number constraints | `+91` + exactly 10 digits, 6-digit code, no real SMS; a real Indian number will not receive an OTP without DLT |
| `applicationId` freeze | Cannot be renamed after first publication — this is the one item with no undo |
