# Maneeo Firebase identity migration

The in-repository application identity is now:

- Android package: `com.maneeo.store` (was `com.maneeo.app` until 2026-12-30)
- iOS bundle ID: `com.maneeo.app`
- Flutter package: `maneeo`

On 2026-10-25, the Android app moved to the clean Maneeo Firebase project `maneeo-848b2`. Its registered package is `com.maneeo.store` (Firebase app `1:860224627639:android:3dcfaf2a9fcdedf90d7e32`; the old `com.maneeo.app` registration still exists for already-installed test builds), and the checked-in Android and Flutter configuration target that project.

The iOS configuration still targets the previous development project until `com.maneeo.app` is registered in `maneeo-848b2` and a new `GoogleService-Info.plist` is downloaded. Do not treat iOS Firebase authentication as migrated until that step is complete.

Before relying on Firebase Authentication for release:

1. Register the iOS app in `maneeo-848b2` and replace `ios/Runner/GoogleService-Info.plist`.
2. Re-run `flutterfire configure` from `app/` once the Firebase CLI account can access `maneeo-848b2`.
3. Register the upload and Play App Signing SHA-1/SHA-256 certificates required by Android Phone Authentication.
4. Run a real-device phone sign-in smoke test on Android, then on iOS after its migration.

The Android registration and checked-in client configuration agree. Firebase authentication is not considered fully migrated until backend credentials, Android device authentication, and the pending iOS steps are verified.
