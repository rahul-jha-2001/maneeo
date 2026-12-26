# Google Play — India Release Compliance

> **Generated:** 2026-10-16
> **Scope:** Publishing the Flutter Android app (`app/`) on Google Play for Indian users, plus the Indian-law obligations that apply to the product as built.
> **Method:** Primary sources (Google Play Policy Centre / Play Console Help, Android Developers, MeITy, RBI, TRAI) cross-checked against the actual repository (`store/app/android/`, `store/app/lib/`, `store/app/pubspec.yaml`) and the product definition in `app/PRODUCT.md`.
> **Status:** Research + codebase audit, plus the first round of release-compliance fixes (§5.2). Not legal advice; confirm financial, tax and data-protection positions with Indian counsel.

---

## 0. Executive summary

The product is a **retail POS / inventory / barcode-billing app for small Indian shops**. It is **not** in any Google Play *regulated category* (no lending, gaming, trading, crypto), so the Play-specific India rules for PROG, SEBI and RBI do **not** apply. The real work is:

1. **Generic Play release hygiene** — the app is currently a pre-release scaffold in several release-critical ways (debug signing, placeholder identity, no privacy policy).
2. **India's DPDP Act 2023 + DPDP Rules 2025** — the app stores personal data of shop staff **and of the shops' customers** (names, phone numbers, credit/udhaar balances, UPI IDs). This is the largest legal exposure.
3. **Google Play's own account/download gates** — identity verification, and (if a personal account) the closed-test gate of **12 testers × 14 continuous days**.

### Audit verdict at a glance

| Area | Status | Evidence |
|---|---|---|
| `targetSdk` meets the 31 Aug 2026 requirement (API 36) | ✅ Pass | `store/app/android/app/build.gradle.kts:31` via Flutter default `FlutterExtension.kt:34` |
| HTTPS-only API in release builds | ✅ Pass | `store/app/lib/core/config/app_config.dart:13-24` |
| No high-risk permissions (no SMS/call-log/location) | ✅ Pass | `store/app/android/app/src/main/AndroidManifest.xml:2-5` |
| No third-party analytics/crash SDKs | ✅ Pass | `store/app/pubspec.yaml` (firebase_core, firebase_auth only) |
| Release build signing | 🟡 Config ready | `build.gradle.kts` now reads `key.properties` and falls back to debug only when absent; the keystore itself must still be generated — see [`android-release-signing.md`](./android-release-signing.md) |
| Privacy policy (URL + in-app) | 🟡 Content + screen done | Draft policy at `store/app/assets/legal/privacy_policy.md`, rendered by `features/legal/presentation/legal_document_page.dart`, linked from Welcome and the profile page. Needs review by counsel and an HTTPS URL |
| Account deletion flow | ✅ Self-serve | `features/legal/presentation/account_deletion_page.dart` (from the profile page) calls `DELETE /api/v1/auth/me`, which de-identifies the user in place and deletes the Firebase account — see §5.4. The Play Console deletion link still has to be published |
| Prominent disclosure before camera access | ✅ Done | `features/scanner/presentation/camera_disclosure_gate.dart`, wrapped around the scanner in `barcode_scanner_view.dart` |
| Reviewer sign-in instructions | ❌ Fail | app is phone-OTP + membership-approval gated; no demo path defined |
| App identity (`label`, `applicationId`) | ✅ Chosen | `android:label="Maneeo"`, `com.maneeo.app` |
| DPDP consent notice / retention / grievance | 🟡 Policy covers it; no consent capture | no consent surface exists in-app |
| TRAI DLT registration for OTP SMS | ⚠️ Unknown | depends on Firebase/Auth SMS path in production |

---

## 1. Google Play account-level requirements (India)

| Item | Requirement |
|---|---|
| Registration fee | One-time **US$25**, charged in INR + applicable GST |
| Google account | **2-Step Verification required** before signup |
| Payment method | Credit/debit card in the **legal name** used for the account (no prepaid, no PayPal) |
| Identity verification | Government photo ID + **proof of address issued within 90 days**; the legal name and address must match **exactly** across ID, address proof, payments profile and the card. Mismatches are the most common rejection cause |
| Account type | **Personal** is sufficient for this product. **Organization** (needs a **D-U-N-S number** from Dun & Bradstreet plus business registration documents) is only required for regulated categories — banking, lending, stock trading, crypto |
| Device verification | New developer accounts must complete device verification (`support…/answer/14316361`) |
| Closed-testing gate | **Personal accounts created after 13 Nov 2023 must run a closed test with 12 testers opted in continuously for 14 days** before production access can be requested. Dropping below 12 resets the window. Organization accounts are exempt (`support…/answer/14151465`) |

**Separate from Play — Android Developer Verification (device-level).** Google is adding an on-device check that an app's developer identity is registered before a normal install, for **any** Android app on certified devices, sideloaded or not. Enforcement is reported to start **30 Sept 2026** in Brazil, Indonesia, Singapore and Thailand, with India expected in **2027**. Google states >99% of Play apps are already covered because it draws on the same identity data, so this mainly matters if APKs are ever distributed outside Play. Dates are subject to change.

---

## 2. Google Play's India-specific policy requirements

The India section of Play's "Requirements for distributing apps in specific countries/regions" (`support…/answer/6223646`) covers **only gaming and finance**:

- **Gaming apps** must comply with the **Promotion and Regulation of Online Gaming (PROG) Act, 2025** (Act No. 32 of 2025). Play prohibits distributing **"online money games"** in India — apps where users pay stakes in expectation of monetary winnings (rummy, poker, real-money fantasy). **Online social games and e-sports are allowed.** The **PROG Rules 2026** were notified (effective 1 May 2026) and the **Online Gaming Authority of India (OGAI)** was constituted 22 April 2026.
- **Stock-trading / investment / securities apps** must comply with **SEBI** rules (SEBI Act 1992, SCRA 1956) and can earn a **"SEBI-verified" badge** by completing the financial-features declaration, holding an active SEBI registration, appearing in the BSE/NSE/MCX/NCDEX app registries, and keeping Play Console entity details consistent with regulatory filings.
- **Lending apps** fall under the **RBI (Digital Lending) Directions, 2025** (8 May 2025). Lending may only be conducted by a **Regulated Entity** (bank, NBFC, HFC, AIFI) or its agent LSP. Since **15 June 2025** Play requires digital lending apps to be tied to an RE and listed in the **RBI Digital Lending App directory** (`support…/answer/16604194`). An app with no regulated entity behind it is illegal.
- A **financial features declaration** in Play Console is mandatory for any app with financial features.

**Relevance to this product: none of the above apply today.** They become relevant only if merchant credit/BNPL/advance features are added (→ RBI) or real-money gaming is introduced (→ PROG). The Customers/credit feature is **ledger bookkeeping** (recording that a shop sold on udhaar), not lending by the app operator.

---

## 3. Indian law that applies regardless of Play category

### 3.1 DPDP Act 2023 + DPDP Rules 2025 — primary exposure

The **Digital Personal Data Protection Rules, 2025** were notified **13 Nov 2025** and phase in over three dates:

| Phase | Date | What activates |
|---|---|---|
| 1 | **13 Nov 2025** | Data Protection Board of India operational (complaints are being accepted now) |
| 2 | **13 Nov 2026** | Consent Manager framework |
| 3 | **13 May 2027** | Full substantive obligations — consent notices, rights fulfilment, breach notification, security safeguards, processor contracts |

Departures from GDPR that matter for a mobile app:

- **No "legitimate interests" basis.** Processing needs consent (or another narrow ground). This includes analytics.
- Consent must be **free, specific, informed, unconditional and unambiguous**; bundling analytics consent into app use is risky.
- **"Child" means under 18.** Verifiable parental consent is required, and **behavioural tracking/profiling/targeted advertising to children is banned**. Self-declared age is explicitly insufficient.
- **Extraterritorial**: applies to any entity offering goods/services to individuals in India, with no revenue or user-count threshold.
- Notice must be available in the **22 languages** of the 8th Schedule.
- Data-principal rights: access, correction, erasure, grievance redressal, nomination — with short prescribed response timelines.
- Penalties are **fixed maxima**, not turnover-based: up to **₹250 crore** (security safeguards), **₹200 crore** (consent / children's data), **₹50 crore** (rights), **₹20 crore** (non-compliance with Board orders). They apply equally to a one-person studio.

**As applied to this product, the app operator is a Data Fiduciary for:**

| Data principal | Personal data processed | Where |
|---|---|---|
| Shop owner / staff (app users) | Phone number, name, role/membership, store association | Firebase Auth (`store/app/lib/features/auth/data/auth_gateway.dart`), backend `users` |
| The shop's **customers** | Name, phone number, credit/udhaar balances and due dates, purchase history | `store/app/lib/features/customers/domain/customer_summary.dart:42-60`, `lib/features/billing/presentation/checkout/credit_checkout_view.dart:6-10` |
| Store business data | UPI VPA + payee name | `lib/features/billing/presentation/checkout/upi_setup_sheet.dart:8-9,82-83` |
| Product data | Product photos, images sent to the visual matcher | `lib/features/inventory/data/image_picker_photo_capture.dart`, backend `visual/` |

Consequences to design for: a plain-language consent notice surfaced at onboarding, purpose limitation (POS data must not be repurposed for marketing without separate consent), a retention and erasure path for customer records, a named grievance contact, a breach-notification runbook, and processor agreements covering Firebase/Google, hosting, and any image-processing pipeline. Note that **shop staff can be under 18** in family-run stores — if a user could be a minor, the child provisions apply.

### 3.2 Other Indian regimes

- **IT Act 2000 + IT (Intermediary Guidelines) Rules 2021** — applies to intermediaries/UGC hosts: grievance officer, ~36-hour action on complaints, monthly compliance reports above 5M users, DPO. A POS app is normally outside scope unless chat or user-generated content is added.
- **CERT-In Directions (28 April 2022)** — report specified cyber incidents within **6 hours**; retain logs **180 days**; keep KYC/transaction records **5 years**; sync clocks via NTP.
- **Consumer Protection (E-Commerce) Rules 2020** — relevant only if a marketplace/e-commerce surface is operated.
- **TRAI / DLT** — A2P SMS to Indian numbers (including OTPs) requires **DLT registration**: Principal Entity, sender-ID (header) approval, and pre-approved content templates. This affects Firebase phone-auth OTP delivery in production.
- **GST** — India-based developers self-determine and pay GST on Play sales to Indian users; Google charges and remits GST on behalf of non-India developers. Sales to foreign users are exports (file a LUT for zero-rating). Income tax/TDS applies to payouts.
- **Advertising/content** — post-PROG, advertising of online money games is prohibited; Play ads policy and ASCI guidance apply.

---

## 4. Generic Play requirements that gate the release

- **Target API level** — from **31 Aug 2026** new apps and updates must target **Android 16 / API 36**; existing apps need API 35+ to stay available to new users on newer devices. An extension to **1 Nov 2026** can be requested.
- **Data safety form** — must accurately declare every SDK's collection and sharing.
- **Privacy policy** — active HTTPS URL, linked on the store listing **and** inside the app, required when the app touches sensitive data or targets children.
- **Account deletion** — in-app path plus a Console link, mandatory when the app lets users create accounts.
- **Prominent disclosure + consent** before accessing sensitive data (camera, photos).
- **App access instructions** for reviewers — mandatory when access is gated by login or approval.
- **Content rating questionnaire**, target-audience and ads declarations, **Play App Signing**, Android App Bundle.
- **Spam / minimum functionality** policy if the app is thin or a webview wrapper.

---

## 5. Codebase audit (evidence-backed)

All paths are relative to the repository root.

### 5.1 Passing

- **Target API level.** `store/app/android/app/build.gradle.kts:31` sets `targetSdk = flutter.targetSdkVersion`; the vendored Flutter SDK resolves this to **36** (`.tooling/flutter/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt:34`). `compileSdk` = 36, `minSdk` = 24. This already satisfies the 31 Aug 2026 requirement.
- **Transport security.** `store/app/lib/core/config/app_config.dart:13-24` requires `API_BASE_URL` via `--dart-define` in release mode and **throws** unless it starts with `https://`. The cleartext default (`http://192.168.29.254:8000`) is debug/profile only.
- **Permission surface.** `store/app/android/app/src/main/AndroidManifest.xml:2-5` declares only `INTERNET`, `CAMERA`, `VIBRATE`, plus `<uses-feature android:name="android.hardware.camera" android:required="false">`. No SMS, call-log, contacts, location or background-location permissions → **no Permissions Declaration Form** and no high-risk-permission review.
- **Third-party SDK footprint.** `store/app/pubspec.yaml` adds only `firebase_core` and `firebase_auth` from Google. No Analytics, Crashlytics, Firestore, or ad SDKs → a smaller Data safety disclosure and fewer processor agreements.

### 5.2 Implemented on this branch

| Item | What changed |
|---|---|
| Release signing | `store/app/android/app/build.gradle.kts` loads `android/key.properties` into a `release` signing config and falls back to the debug key only when the file is absent. `key.properties.example` is tracked; `key.properties`, `*.jks`, `*.keystore` were already ignored. |
| Privacy policy | Canonical text at `store/app/assets/legal/privacy_policy.md`, parsed by `features/legal/application/legal_document.dart` and rendered by `features/legal/presentation/legal_document_page.dart`. Reachable from the Welcome screen **before sign-in** and from the profile page. |
| Camera prominent disclosure | `features/scanner/data/camera_disclosure_preferences.dart` records acknowledgment once per install. `features/scanner/presentation/camera_disclosure_gate.dart` renders the disclosure and withholds the camera widget until the user accepts, so the disclosure always precedes the system prompt. Wired inside `barcode_scanner_view.dart`, which is the single choke point for both billing and inventory scanning. |
| Account deletion (self-serve) | `features/legal/presentation/account_deletion_page.dart`, entered from the profile page (`features/profile/presentation/profile_page.dart`), calls `DELETE /api/v1/auth/me` via `session_controller.dart:deleteAccount()`. States what is deleted, what is retained, and the sole-owner blocker; requires explicit confirmation; erases the personal data on the server and signs the user out. Backend in `store/backend/src/identity/`. |

### 5.3 Remaining before production

1. **Generate and register the upload keystore.**
   The Gradle config is ready, but no keystore exists yet. Follow [`android-release-signing.md`](./android-release-signing.md), then enrol in **Play App Signing**.
2. **Have the privacy policy reviewed and published.**
   `store/app/assets/legal/privacy_policy.md` is a draft with unresolved placeholders (`[COMPANY LEGAL NAME]`, `[REGISTERED ADDRESS]`, `[GRIEVANCE EMAIL]`, `[DATE]`, `[PROVIDER DETAILS]`). It needs counsel review, then an HTTPS URL linked both in Console and in-app.
3. **Publish the Console account-deletion link.**
   Self-serve deletion is implemented (§5.4). Play still requires the deletion route to be declared in Play Console alongside the in-app path.
4. **No reviewer sign-in path.**
   The flow is phone OTP → store selection → membership approval (`lib/features/auth/presentation/`). Google's reviewers cannot get past this without instructions; Play requires sign-in details for gated apps.
5. **Firebase app registration remains.**
   The chosen identity is `android:label="Maneeo"` and `applicationId = "com.maneeo.app"`. Register both native apps and regenerate Firebase configuration before device authentication is considered migrated.
6. **No DPDP consent capture.**
   The policy describes consent, but the app records none: there is no consent notice at onboarding and no consent artefact to produce if the Data Protection Board asks. The privacy contact is currently a placeholder (`privacy@example.com` in `account_deletion_page.dart`).

### 5.4 Account deletion — self-serve (implemented)

Self-serve deletion is implemented. `DELETE /api/v1/auth/me` (`store/backend/src/identity/router.py`) calls `IdentityService.delete_account` (`store/backend/src/identity/service.py`), and `account_deletion_page.dart` invokes it through `session_controller.dart:deleteAccount()`. The endpoint requires an `Idempotency-Key` header like the repo's other mutations and returns `{deleted, deleted_at, retained_store_ids}`.

What it does:

- **De-identifies the user in place.** The `users` row is not deleted: `phone_number` becomes `+deleted:<uuid>`, `firebase_uid` becomes `deleted:<uuid>`, `display_name` becomes `Deleted user` (`DELETED_DISPLAY_NAME`), and `is_active` is set false. The row is retained because billing, inventory, barcode, membership-role and audit rows reference `users.id` with `ON DELETE RESTRICT`; clearing those fields is what removes the personal data while preserving referential integrity. This is the substantive legal point — `is_active = false` alone would not be erasure under the DPDP Act, so the identifying fields are the part that matters.
- **Removes staff access.** The user's non-owner (staff) store memberships are deleted outright, whatever their status, and their store-access ("join") requests are deleted including decided ones. The decision itself is not lost: `store_access_audit_events.access_request_id` is `ON DELETE SET NULL` and the event keeps its own copy of the request id.
- **Retains an owner membership.** A store must have exactly one owner (`uq_store_single_owner`) and `chk_store_memberships_owner_active` forbids suspending an owner. So a shop whose sole owner deletes their account stays on the books with a de-identified owner, and its billing history survives. Those shop ids come back in `retained_store_ids`.
- **Refuses an unsafe owner deletion with HTTP 409.** When the caller is the only owner of a shop that still has other members of any status, the request is rejected with `sole_store_owner_cannot_delete_account`, listing the affected shop ids and names, rather than leaving those staff with a shop nobody can administer. `account_deletion_page.dart` shows the refusal with the shop names.
- **Deletes the Firebase account afterwards.** `AdminSdkUserAdmin.delete_user` runs after the database commit.

Residual gaps:

- **Firebase deletion is best-effort.** A failure in `delete_user` is logged for operators (`"Account … was erased but Firebase account … was not deleted"`) and **not** surfaced to the caller, because by then the caller's token no longer resolves and a retry is impossible. If that call fails — for example because Firebase is unreachable — the phone number can remain in Firebase Authentication even though the platform records are erased. That log line needs monitoring, and any survivors need reconciling by hand.
- **Shop-held customer records are out of scope.** This endpoint erases the app user's own account and personal data. The personal data a shop holds about *its* customers (names, phone numbers, credit/udhaar balances) is not touched by it; erasing or anonymising those records is a separate workflow the product still needs for its DPDP retention-and-erasure obligation (§3.1).

### 5.5 Data safety form inputs (draft)

Based on the audit, the declaration must cover at least:

| Data type | Collected | Shared | Purpose | Source in repo |
|---|---|---|---|---|
| Phone number | Yes | Firebase (auth) | Account management, authentication | `auth_gateway.dart:43,61` |
| Name | Yes | Backend | Account / store membership | `features/auth/presentation/profile_setup_page.dart` |
| Photos / camera (product images) | Yes | Backend / visual matcher | App functionality | `inventory/data/image_picker_photo_capture.dart` |
| Camera (barcode frames) | On-device only | No | App functionality | `scanner/presentation/barcode_scanner_view.dart` |
| Other personal info (customer names, phones) | Yes (third-party data principals) | Backend | App functionality (credit ledger) | `customers/domain/customer_summary.dart:42-60` |
| Financial info (credit balances, dues, UPI VPA) | Yes | Backend | App functionality | `credit_checkout_view.dart`, `upi_setup_sheet.dart:82-83` |

ML Kit object detection and barcode decoding run **on-device** (`google_mlkit_object_detection` in `pubspec.yaml`), so they should not be declared as off-device collection.

---

## 6. Release checklist

> This checklist was the original snapshot. Ongoing tracking now lives in [`TODO-COMPLIANCE.md`](./TODO-COMPLIANCE.md).

### Account
- [ ] Enable 2-Step Verification on the Google account
- [ ] Prepare photo ID + proof of address issued within 90 days; make name/address match everywhere
- [ ] Register, pay US$25, complete identity and device verification
- [ ] Decide Personal vs Organization (Personal is sufficient for this product)

### Technical
- [ ] Generate an upload keystore and create `android/key.properties`, then enrol in Play App Signing (Gradle is wired — see [`android-release-signing.md`](./android-release-signing.md))
- [ ] Choose the store-facing app name and finalize `applicationId`
- [ ] Confirm release builds are produced with `--dart-define=API_BASE_URL=https://…`
- [ ] Build and upload an Android App Bundle

### Store listing and declarations
- [ ] Privacy policy reviewed by counsel, live at an HTTPS URL, linked in Console **and** in-app
- [x] In-app privacy policy reachable before sign-in and from the profile page
- [x] In-app account deletion path and backend endpoint — still needs the Console deletion link (§5.4)
- [ ] Data safety form matching §5.5
- [x] Prominent disclosure before the first camera request
- [ ] Content rating questionnaire, target audience, ads declaration
- [ ] Reviewer sign-in instructions / demo store with a documented path through membership approval

### India legal
- [ ] DPDP consent notice at onboarding (plain language; plan for 22-language coverage) — the policy text exists but no consent is captured
- [ ] Retention, erasure and grievance process for account and customer data
- [ ] Processor agreements for Firebase/Google, hosting, and the image pipeline
- [ ] CERT-In: 180-day log retention and a 6-hour incident-reporting path
- [ ] DLT registration for OTP SMS if sending to Indian numbers in production
- [ ] GST position confirmed before monetization

### Process
- [ ] If publishing from a personal account: recruit 12 testers, keep them opted in for 14 continuous days, then apply for production access
- [ ] Re-check targets annually: the next API-level deadline is 31 Aug 2027

---

## 7. Sources

- Play: [Requirements for distributing apps in specific countries/regions](https://support.google.com/googleplay/android-developer/answer/6223646?hl=en-IN) — India section (PROG Act, SEBI badge, RBI)
- Play: [Prepare your app for review](https://support.google.com/googleplay/android-developer/answer/9859455?hl=en-IN)
- Play: [App testing requirements for new personal developer accounts](https://support.google.com/googleplay/android-developer/answer/14151465)
- Play: [Personal loans in India](https://support.google.com/googleplay/android-developer/answer/16604194?hl=en-IN)
- Android: [Target API level requirement](https://developer.android.com/google/play/requirements/target-sdk)
- Android: [Developer verification](https://developer.android.com/developer-verification)
- MeitY: [PROG Act 2025 (PDF)](https://www.meity.gov.in/static/uploads/2025/10/8a7f103cefc68ed8aaa2ebc9a2ed7c13.pdf)
- Digital India: [PROG Rules 2026](https://www.digitalindia.gov.in/press_release/promotion-and-regulation-of-online-gaming-rules-2026/)
- RBI: [(Digital Lending) Directions, 2025](https://www.rbi.org.in/scripts/NotificationUser.aspx?Id=12848)
- MeitY: DPDP Rules 2025 notified 13 Nov 2025 — [phased timeline](https://lawminded.in/article/dpdp-rules-2025-compliance-timeline)
- Google: [India tax information](https://support.google.com/product-documentation/answer/15152449?hl=en-IN) · [GST and FIRC for India sales](https://support.google.com/paymentscenter/answer/7421525?hl=en-IN)
- TRAI: [Advice to Senders / DLT](https://trai.gov.in/advice-to-senders)
