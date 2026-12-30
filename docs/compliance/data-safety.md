# Google Play Data safety — answer sheet

> Companion to [TODO-COMPLIANCE.md](TODO-COMPLIANCE.md) §3.2. Derived from the
> release code on 2026-10-29 and re-checked on 2026-12-30 (push notifications,
> ML Kit diagnostics), not from an earlier draft. Re-check whenever a
> dependency, permission, endpoint or store feature changes.

## How Play defines the terms here

Quoted from Google's form guidance, because the answers hinge on it:

- **Collected** — data transmitted off the user's device, *including* by
  libraries and SDKs, whether it goes to us or to a third party.
- **Not collected** — data accessed and processed only on the device.
- **Shared** — transferred to a third party. Transfer to a **service provider**
  that processes data on our behalf and on our instructions is **not** sharing.
  Firebase and the backend host are service providers, so the sharing answer is
  **No**.
- **Required** — the app's primary functionality needs it. **Optional** — the
  user can use the app without providing it.

## Top-level answers

| Console question | Answer | Basis |
|---|---|---|
| Does your app collect or share any of the required user data types? | **Yes** | table below |
| Is all collected data encrypted in transit? | **Yes** | release builds refuse a non-HTTPS `API_BASE_URL` (`store/app/lib/core/config/app_config.dart:31-36`); Firebase Auth and the API are HTTPS-only |
| Do you provide a way for users to request deletion of their data? | **Yes** | Profile → Delete account → `DELETE /api/v1/auth/me`; scope described below |
| Committed to the Play Families policy | No | business tool, not directed at children |
| Independent security review (MASA) | No | not performed |

## Data types to declare

| Category | Type | Collected | Shared | Required / optional | Purposes | Evidence |
|---|---|---|---|---|---|---|
| Personal info | Phone number | Yes | No | Required | Account management, App functionality | Phone sign-in (`features/auth/`), `users.phone_number` |
| Personal info | Name | Yes | No | Required | Account management | Profile setup, `users.display_name` |
| Personal info | User IDs | Yes | No | Required | Account management, App functionality | Firebase UID and backend user id used for every authenticated request |
| Personal info | Name (shop customers) | Yes | No | Required | App functionality | Customer directory, `customers.display_name` |
| Personal info | Phone number (shop customers) | Yes | No | Required | App functionality | Customer directory, `customers.phone_number` |
| Photos and videos | Photos | Yes | No | Optional | App functionality | Product photo capture and upload, `POST /api/v1/products/{id}/images` |
| Financial info | Purchase history | Yes | No | Required | App functionality | Bills and settlements created by the operator |
| Financial info | Other financial info | Yes | No | Required | App functionality | Customer credit balances (udhaar) |
| Device or other IDs | Device or other IDs | Yes | No | Required | App functionality, Developer communications | Installation UUID used for offline operation ordering and idempotency, `features/offline/data/device_identity_store.dart`; FCM push token and Firebase installation ID for order notifications, `device_push_tokens` (deleted at sign-out and account deletion) |
| Financial info | Other financial info (shop UPI ID) | Yes | No | Optional | App functionality | Payment QR setup |
| App info and performance | Diagnostics | Yes | No | Required | Analytics | Collected by Google's ML Kit and Firebase SDKs (device model, app version, performance data). Confirm against Google's ML Kit and Firebase data disclosure pages before submitting |

The two customer rows are data the **shop operator** records about their own
customers, not about the signed-in user. They are declared because Play's
definition is about data leaving the device, not about whose data it is.

## Deliberately not declared

| Category | Why not |
|---|---|
| Location (coarse or precise) | Never requested; no location permission; location is not inferred from IP |
| Contacts | Phone numbers are typed by the operator; the device address book is never read |
| Messages, email, SMS | The app sends no messages and reads no inbox |
| Calendar, files and docs, audio, health, installed apps | Not accessed |
| Web browsing | No browser surface |
| App activity (interactions, search history) | No analytics SDK and no off-device event logging |
| Crash logs | No crash-reporting SDK; Flutter debug logging stays on the device. Diagnostics from ML Kit and Firebase are declared above |
| Camera (scanner) | Frames are analysed on the device for barcodes and never transmitted; deliberate product photos are covered by *Photos* |
| On-device ML (ML Kit barcode, ONNX embeddings) | Processing happens on the device; embeddings are not uploaded |

## Deletion scope

The in-app deletion flow de-identifies the app user (phone number and name
replaced, Firebase sign-in removed, memberships and access requests deleted) and
retains the shop's business records — bills, customers, stock movements and
product images — because the shop owns them, not the individual. The privacy
policy states this split; the Console deletion answer is still **Yes**.

## Judgment calls to confirm before submitting

1. **Shop customer name and phone.** Recommended: declare, as above. The
   alternative reading — that they are ordinary business records rather than
   "user data" — is defensible but weaker under Play's "data off device"
   definition.
2. **Installation UUID.** Recommended: declare as *Device or other IDs*. It is an
   app-scoped identifier that survives sign-out, which matches Play's wording
   for identifiers that relate to an app or installation.
3. **User IDs.** Recommended: declare. If the phone number alone is declared, the
   internal id is arguably implied; declaring it costs nothing and avoids a
   mismatch finding.
4. **Photos optional.** Recommended: optional, because a product can be created
   and sold without one.

## Still outstanding, not data safety

- Privacy policy public HTTPS URL (the form cannot be submitted without it).
- Account-deletion URL for the Console (the in-app route exists).
- If a runtime model download ships later (`docs/TODO.md`), it is a static
  asset fetch, not user data, so these answers do not change.
