# Maneeo Firebase identity migration

The in-repository application identity is now:

- Android package: `com.maneeo.app`
- iOS bundle ID: `com.maneeo.app`
- Flutter package: `maneeo`

The Firebase project remains the development project `some-shit-69380`; Firebase project IDs cannot be renamed. On 2026-10-24, new Android and iOS apps named Maneeo were registered with `com.maneeo.app`, and their generated configuration replaced the old Android-only registration locally.

The development project still contains the retired `com.rahul.unknown` Android registration. Firebase's generated `google-services.json` therefore lists both clients, while Gradle selects the Maneeo client by the current `com.maneeo.app` application ID. Remove the retired registration in the Firebase Console after confirming that no old development build still depends on it; do not hand-edit it out of the generated file.

Before relying on Firebase Authentication for release:

1. Decide whether the final production Firebase project should remain this development project or be a new Maneeo-named project.
2. If it changes, run `flutterfire configure` from `app/` and select both platforms.
3. Register the debug, upload, and Play App Signing SHA-1/SHA-256 certificates required by Phone Authentication.
4. Run a real-device phone sign-in smoke test on both platforms.

The app registrations and checked-in credentials now agree, but Firebase device authentication is not considered verified until the certificate and real-device steps are complete.
