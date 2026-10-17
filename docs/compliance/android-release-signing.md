# Android release signing

> **Status:** Implemented in `unknown/android/app/build.gradle.kts`. Generated 2026-10-16.

Google Play will not accept an app bundle signed with the Android debug key. Release builds must be signed with a dedicated **upload key**, and the app must be enrolled in **Play App Signing** so Google holds the actual distribution key.

The Gradle config reads signing material from `unknown/android/key.properties`. When that file is absent, release builds fall back to the debug key so `flutter run --release` and local testing keep working — but such an artifact is **not publishable**.

## One-time setup

1. **Generate an upload keystore.** Run from `unknown/android`:

   ```sh
   keytool -genkey -v -keystore upload-keystore.jks -storetype JKS \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

   Keep this file and its passwords somewhere durable and backed up. Losing the upload key is recoverable through Play support, but it is avoidable friction.

2. **Create `android/key.properties`** from the checked-in template:

   ```sh
   cp key.properties.example key.properties
   ```

   Then fill in `storePassword`, `keyPassword` and `keyAlias`. `storeFile` is resolved relative to `unknown/android/app/`, so `../upload-keystore.jks` refers to `unknown/android/upload-keystore.jks`.

3. **Enrol in Play App Signing.** In Play Console, when the first app bundle is uploaded, choose to let Google manage the app signing key and register the keystore above as the upload key.

## Verify

```sh
cd unknown
flutter build appbundle --release
```

The output under `build/app/outputs/bundle/release/` should be signed with the upload key, not the debug key. If `key.properties` is missing or its `storeFile` does not exist, the build falls back to debug signing and reports a clear error only for a malformed file — check the signing config before uploading.

## What is git-ignored

`unknown/android/.gitignore` already excludes `key.properties`, `**/*.keystore` and `**/*.jks`. The template `key.properties.example` is intentionally tracked.
