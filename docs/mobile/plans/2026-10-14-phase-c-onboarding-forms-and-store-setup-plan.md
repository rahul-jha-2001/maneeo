# Onboarding Forms and Store Setup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply the Ink Ledger onboarding shell to the real phone, OTP, profile, create/join, pending and store-selection states, including the required store-type selector.

**Architecture:** Keep session state and Firebase/backend calls unchanged except where the store-create method gains `StoreType`. Split the existing combined create/join presentation into a path chooser and focused forms while retaining one `SessionNeedsStoreAction` domain state. Reuse Material 3 primitives and local artwork.

**Tech Stack:** Flutter, Dart, Riverpod, Firebase Auth, Material 3, Flutter widget tests

**Spec:** `docs/mobile/specs/2026-10-14-ink-ledger-onboarding-and-store-type-design.md`

## Global Constraints

- Phase A backend contract and Phase B Flutter foundation must be complete first.
- Store type is required only when creating a store.
- Staff joining a store must not select or edit store type.
- Retain one semantic OTP field, six visual cells, paste and one-time-code autofill.
- Preserve create-store retry safety by retaining an idempotency key across uncertain network failure for the unchanged normalized name/type payload.
- Collapse illustration before functional content at small height, open keyboard or 200% text.

## Review Focus

- Changing store name or type after an uncertain create failure generates a new idempotency identity; an unchanged retry reuses it.
- Pasted six-digit OTP and platform autofill populate all visual cells and submit only once.
- Back navigation from create/join returns to path choice without signing out or losing the authenticated profile.
- A pending user whose request becomes approved reaches Home after foreground refresh without duplicate requests.
- Every error remains attached to the relevant field/action and does not erase valid input.

---

### Task 1: Add Flutter StoreType domain contract

**Files:**
- Create: `store/app/lib/features/auth/domain/store_type.dart`
- Modify: `store/app/lib/features/auth/domain/auth_models.dart`
- Modify: `store/app/lib/features/auth/application/session_controller.dart`
- Test: `store/app/test/features/auth/domain/store_type_test.dart`
- Test: `store/app/test/features/auth/application/session_controller_test.dart`

**Interfaces:**
- Produces: `enum StoreType`, `StoreType.apiValue`, `StoreType.label`, `StoreType.fromApi`, and `createStore(String storeName, StoreType storeType)`

- [ ] **Step 1: Write parsing, serialization and request tests**

Cover all eight mappings, reject unknown API values, parse `store_type` in `StoreMembershipSummary`, serialize it back, and assert create-store sends:

```dart
{'name': 'Rahul Store', 'store_type': 'kirana_grocery'}
```

Add an uncertain-network test showing the normalized identical payload retains its key; changing either field clears that retained key.

- [ ] **Step 2: Run tests and verify failure**

Run: `cd app && flutter test test/features/auth/domain/store_type_test.dart test/features/auth/application/session_controller_test.dart`
Expected: FAIL because `StoreType` and the new signature do not exist.

- [ ] **Step 3: Implement the typed contract**

Define eight enum values with exhaustive switches for `apiValue` and `label`. Add required `storeType` to `StoreMembershipSummary`. Change controller creation to:

```dart
Future<void> createStore(String storeName, StoreType storeType)
```

Normalize with trimmed store name plus `storeType.apiValue` before managing the retained idempotency key. Do not use labels in API payloads.

- [ ] **Step 4: Run domain and controller tests**

Run: `cd app && flutter test test/features/auth/domain/store_type_test.dart test/features/auth/application/session_controller_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/auth/domain store/app/lib/features/auth/application/session_controller.dart store/app/test/features/auth/domain store/app/test/features/auth/application
git commit -m "feat(auth): add typed store classification contract"
```

### Task 2: Polish phone and OTP states

**Files:**
- Modify: `store/app/lib/features/auth/presentation/phone_sign_in_page.dart`
- Create: `store/app/assets/illustrations/onboarding/phone_receipt.png`
- Test: `store/app/test/features/auth/presentation/phone_sign_in_page_test.dart`

**Interfaces:**
- Consumes: `OnboardingScaffold`
- Produces: validated Indian phone entry and accessible OTP behavior

- [ ] **Step 1: Write behavior and responsive tests**

Test empty, non-digit, fewer/more than ten digits, valid `+91` formatting, `TextInputType.phone`, `AutofillHints.oneTimeCode`, six-digit paste, masked destination copy, change-number behavior, provider error retention, 360×640 keyboard-open layout and 200% text layout.

- [ ] **Step 2: Run tests and verify the missing behavior**

Run: `cd app && flutter test test/features/auth/presentation/phone_sign_in_page_test.dart`
Expected: FAIL on local length validation, OTP autofill and new copy/layout assertions.

- [ ] **Step 3: Refactor presentation without changing Firebase gateway semantics**

Render phone and OTP as two states inside `OnboardingScaffold`. Add digit-only formatter and exact ten-digit validation before `_sendOtp`. Add `autofillHints: const [AutofillHints.oneTimeCode]` to the semantic OTP field. Keep one controller and one focus node; do not implement six independent fields.

Add resend countdown only if the existing gateway exposes and tests a resend token. If it does not, keep a disabled explanatory resend row and create a separate follow-up rather than inventing unsupported behavior in this task.

- [ ] **Step 4: Run targeted tests**

Run: `cd app && flutter test test/features/auth/presentation/phone_sign_in_page_test.dart`
Expected: PASS with no overflow exceptions.

- [ ] **Step 5: Commit**

```bash
git add store/app/assets/illustrations/onboarding/phone_receipt.png store/app/lib/features/auth/presentation/phone_sign_in_page.dart store/app/test/features/auth/presentation/phone_sign_in_page_test.dart
git commit -m "feat(onboarding): polish phone and OTP verification"
```

### Task 3: Polish display-name setup

**Files:**
- Modify: `store/app/lib/features/auth/presentation/profile_setup_page.dart`
- Create: `store/app/assets/illustrations/onboarding/profile_ledger.png`
- Test: `store/app/test/features/auth/presentation/profile_setup_page_test.dart`

**Interfaces:**
- Consumes: `OnboardingScaffold` and existing `submitProfile(String)`
- Produces: accessible 1–100-character display-name form

- [ ] **Step 1: Write validation and layout tests**

Test whitespace-only, 101-character and valid trimmed names; exact copy; disabled submitting state; inline error; keyboard-open 360×640; 200% text.

- [ ] **Step 2: Run the test and verify failure**

Run: `cd app && flutter test test/features/auth/presentation/profile_setup_page_test.dart`
Expected: FAIL on max-length and new layout/copy assertions.

- [ ] **Step 3: Apply the shared shell and validation**

Use heading **What should we call you?**, supporting text from the spec, `AutofillHints.name`, word capitalization and a visible counter only near the limit. Keep Sign out in an overflow/menu action rather than beside the primary task.

- [ ] **Step 4: Run the focused test and commit**

Run: `cd app && flutter test test/features/auth/presentation/profile_setup_page_test.dart`
Expected: PASS.

```bash
git add store/app/assets/illustrations/onboarding/profile_ledger.png store/app/lib/features/auth/presentation/profile_setup_page.dart store/app/test/features/auth/presentation/profile_setup_page_test.dart
git commit -m "feat(onboarding): clarify display-name setup"
```

### Task 4: Split store choice from create/join forms

**Files:**
- Create: `store/app/lib/features/auth/presentation/store_path_page.dart`
- Create: `store/app/lib/features/auth/presentation/create_store_page.dart`
- Create: `store/app/lib/features/auth/presentation/join_store_page.dart`
- Create: `store/app/lib/features/auth/presentation/widgets/store_type_sheet.dart`
- Create: `store/app/assets/illustrations/onboarding/store_path.png`
- Modify: `store/app/lib/features/auth/presentation/store_action_page.dart`
- Test: `store/app/test/features/auth/presentation/store_action_page_test.dart`
- Test: `store/app/test/features/auth/presentation/store_type_sheet_test.dart`

**Interfaces:**
- Consumes: `StoreType`, `createStore(String, StoreType)`, `submitAccessRequest(String)`
- Produces: focused path, create and join views hosted by `StoreActionPage`

- [ ] **Step 1: Write path and form tests**

Test that both path cards show before either form; Create opens name/type form; Join opens code form; back returns to path choice; all eight store types are selectable; create is disabled until name and type are valid; Join never renders store type; normalized join code reaches the controller.

- [ ] **Step 2: Run tests and verify failure**

Run: `cd app && flutter test test/features/auth/presentation/store_action_page_test.dart test/features/auth/presentation/store_type_sheet_test.dart`
Expected: FAIL because the current segmented form has no path pages or type selector.

- [ ] **Step 3: Implement focused pages with Material primitives**

Keep `StoreActionPage` as a small local navigation host with a private enum `{choose, create, join}`. Use large outlined cards for paths and `showModalBottomSheet<StoreType>` with radio rows for type selection. Preserve typed form values when returning to path choice during the same widget lifetime.

Call:

```dart
ref.read(sessionControllerProvider.notifier).createStore(
  _storeNameController.text.trim(),
  _selectedStoreType!,
);
```

- [ ] **Step 4: Run presentation tests**

Run: `cd app && flutter test test/features/auth/presentation/store_action_page_test.dart test/features/auth/presentation/store_type_sheet_test.dart`
Expected: PASS at normal and 200% text scale.

- [ ] **Step 5: Commit**

```bash
git add store/app/assets/illustrations/onboarding/store_path.png store/app/lib/features/auth/presentation store/app/test/features/auth/presentation
git commit -m "feat(onboarding): add focused create and join store paths"
```

### Task 5: Harden pending approval and store selection

**Files:**
- Modify: `store/app/lib/features/auth/presentation/pending_approval_page.dart`
- Modify: `store/app/lib/features/auth/presentation/store_selection_page.dart`
- Create: `store/app/assets/illustrations/onboarding/pending_request.png`
- Test: `store/app/test/features/auth/presentation/pending_approval_page_test.dart`
- Test: `store/app/test/features/auth/presentation/store_selection_page_test.dart`

**Interfaces:**
- Consumes: current pending-refresh and store-selection controller methods
- Produces: foreground-refreshing pending state and accessible store selection

- [ ] **Step 1: Write lifecycle and responsive tests**

Test explicit Check again, foreground resume causing one refresh, approved refresh transitioning via controller state, Join another store returning to the appropriate action state, create-own-store using the full name/type form instead of a name-only dialog, last-selected ordering where data permits it, and 360×640/200% layouts.

- [ ] **Step 2: Run tests and verify failure**

Run: `cd app && flutter test test/features/auth/presentation/pending_approval_page_test.dart test/features/auth/presentation/store_selection_page_test.dart`
Expected: FAIL on lifecycle refresh, new actions and responsive copy.

- [ ] **Step 3: Implement the hardened states**

Make Pending Approval observe app lifecycle and refresh once on `resumed`, guarded against concurrent refresh. Replace the name-only create dialog with the shared create-store form so store type remains required. Keep store selection operational and illustration-light; every row exposes store name and role as one semantic action.

- [ ] **Step 4: Run auth presentation tests**

Run: `cd app && flutter test test/features/auth/presentation`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/assets/illustrations/onboarding/pending_request.png store/app/lib/features/auth/presentation store/app/test/features/auth/presentation
git commit -m "feat(onboarding): harden approval and store selection states"
```

### Task 6: Cross-feature verification and documentation

**Files:**
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/mobile/plans/2026-10-14-phase-a-store-type-contract-plan.md`
- Modify: `docs/mobile/plans/2026-10-14-phase-b-ink-ledger-onboarding-foundation-plan.md`
- Modify: `docs/mobile/plans/2026-10-14-phase-c-onboarding-forms-and-store-setup-plan.md`

**Interfaces:**
- Consumes: completed Phases A–C
- Produces: verified implementation status and device checklist

- [ ] **Step 1: Run static and automated verification**

Run:

```bash
cd app
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Expected: formatter exit 0, analyzer reports no issues, all tests pass.

Run: `cd backend && ./scripts/run_tests.sh`
Expected: every required backend gate passes.

- [ ] **Step 2: Run physical-device flow**

On a connected Android phone verify:

1. cold-launch native splash has no white flash;
2. first install shows Welcome and later signed-out launch skips it;
3. SMS autofill/paste and Change number work;
4. owner creates each representative type, including `kirana_grocery` and `general_retail`;
5. staff join path never asks for type;
6. pending approval refreshes after background/foreground;
7. keyboard-open screens and increased Android font size keep actions reachable.

- [ ] **Step 3: Update status only after evidence exists**

Check completed boxes in all three plans and add exact command results plus device model/Android version to `docs/PROJECT_PROGRESS.md`. Do not mark physical verification complete from widget tests alone.

- [ ] **Step 4: Refresh graph and commit docs**

Run: `graphify update .`
Expected: graph update completes.

```bash
git add docs app
git commit -m "docs: verify Ink Ledger onboarding flow"
```

## Phase Exit Gate

- [ ] Owner and staff journeys match the design spec.
- [ ] Store type travels from selector to database and back through bootstrap.
- [ ] No presentation dependency was added for OTP, tours, sheets or cards.
- [ ] Full backend and Flutter gates pass.
- [ ] Physical Android verification is recorded separately from automated tests.
