# Android release signing

> **Status:** Implemented in `store/app/android/app/build.gradle.kts`. Generated 2026-10-16.

Google Play will not accept an app bundle signed with the Android debug key. Release builds must be signed with a dedicated **upload key**, and the app must be enrolled in **Play App Signing** so Google holds the actual distribution key.

The Gradle config reads signing material from `store/app/android/key.properties`.
When that file is absent, local `flutter run --release` / `assembleRelease`
work may fall back to the debug key. The Play artifact path is stricter:
`bundleRelease` fails before producing an AAB unless upload signing exists and
the build contains an HTTPS `API_BASE_URL` Dart define.

## One-time setup

1. **Generate an upload keystore.** Run from `app/android`:

   ```sh
   keytool -genkey -v -keystore upload-keystore.jks -storetype JKS \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

   Keep this file and its passwords somewhere durable and backed up. Losing the upload key is recoverable through Play support, but it is avoidable friction.

2. **Create `android/key.properties`** from the checked-in template:

   ```sh
   cp key.properties.example key.properties
   ```

   Then fill in `storePassword`, `keyPassword` and `keyAlias`. `storeFile` is resolved relative to `store/app/android/app/`, so `../upload-keystore.jks` refers to `store/app/android/upload-keystore.jks`.

3. **Enrol in Play App Signing.** In Play Console, when the first app bundle is uploaded, choose to let Google manage the app signing key and register the keystore above as the upload key.

## Verify

Build through the release script, not raw `flutter build`: it also checks the
legal pages, the merged manifest and its permissions, 16 KB alignment and the
signer, and writes `build/play-release/evidence.json`.

```sh
cd store/app
nice -n 10 ionice -c3 python3 tool/play_release.py build \
  --api-base-url https://api.maneeo.shop
```

Do not pass `OFFLINE_DRAFTS_ENABLED=false` or `HTTP_TIMING_LOG`. The output under
`build/app/outputs/bundle/release/` is signed with the upload key, not the
debug key. The bundle command fails when the URL is missing or not HTTPS,
when `key.properties` is absent, or when its configured keystore does not
exist. This distinction preserves convenient local release-mode testing
without allowing a debug-signed or launch-crashing bundle to look
publishable.

## What is git-ignored

`store/app/android/.gitignore` already excludes `key.properties`, `**/*.keystore` and `**/*.jks`. The template `key.properties.example` is intentionally tracked.
