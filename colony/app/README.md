# Maneeo Colony phone app

One app (Android and iPhone) for residents, workers, office staff and the shared gate phone.

## Commands

Needs Node 22.13 or newer (the tests use the built-in SQLite).

```sh
npm install
cp .env.example .env.local     # set the API address
npm run check                  # types, lint, tests
npm run export:android         # bundles the JavaScript only; delete dist/ afterwards
npm start                      # Metro, for a development build
```

The app uses native modules (Firebase), so Expo Go cannot run it. It needs a development build:
`npx expo run:android`, `npx expo run:ios`, or an EAS build. The Android debug build
has been run on an emulator (2026-12-27); iOS and real phones have not been tried.

The first Android build compiles a lot of C++ and can use up all the memory of a 16 GB laptop.
Cap it, for one processor type:

```bash
cd android && systemd-run --user --scope -p MemoryMax=6G -p MemorySwapMax=0 nice \
  taskset -c 0,1 ./gradlew app:assembleDebug --max-workers=2 -PreactNativeArchitectures=x86_64
```

Use `arm64-v8a` instead of `x86_64` for a real phone.

`EXPO_PUBLIC_API_URL` must be set for every build. Without it the app points at the Android
emulator's address for the computer.

## Logging in without Firebase

With `EXPO_PUBLIC_DEV_LOGIN=1` in a development build, a phone number alone logs in with the token
`fake-token:<digits>:<phone>`. The server must run with `DEV_LOGIN=1` (see the backend README).
Release builds do not contain it.

## Firebase set-up still needed

Colony has its own Firebase projects, one test and one live.

1. Create the project and enable Authentication, Phone provider. Set the SMS region to India.
2. Add an Android app with package `shop.maneeo.colony`. Add the SHA-1 and SHA-256 of every signing
   key (debug, upload and Play signing), or phone login fails. Put `google-services.json` in this
   folder.
3. Add an iOS app with bundle id `shop.maneeo.colony`. Put `GoogleService-Info.plist` in this folder.
4. For iPhone push and login: create an APNs key in the Apple developer account and upload it under
   Cloud Messaging. Enable Push Notifications and Time Sensitive Notifications for the app id. Add
   the plist's `REVERSED_CLIENT_ID` as a URL scheme if phone login falls back to reCAPTCHA.
5. Give the backend the same project's service account, so it can verify logins and send push.

Both files are ignored by git. `app.config.ts` adds the Firebase plugins only when they exist; an EAS
build needs them as file secrets.

## How the gate phone keeps entries

- `src/gate/store.ts`: every entry, its number and the visit's new state are saved in one SQLite
  transaction before the screen changes.
- `src/gate/engine.ts`: uploads in order, 100 at a time. Entries the server refuses move to a list
  the guard can see; they are never dropped. PINs are never stored.

`__tests__/outbox.test.ts` kills the database before each statement in turn and checks that nothing
is half saved or lost.
