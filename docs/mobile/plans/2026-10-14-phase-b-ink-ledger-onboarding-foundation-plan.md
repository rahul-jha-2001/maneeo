# Ink Ledger Onboarding Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Establish the reusable Ink Ledger theme, native splash, first-install welcome state and responsive onboarding shell without rewriting the authentication forms.

**Architecture:** Keep `SessionController` authoritative for authentication and store state. Add a separate local, non-critical welcome-seen preference and one app-root gate used only while signed out. Centralize visual tokens and onboarding layout so later screens share responsive and accessible behavior.

**Tech Stack:** Flutter, Dart, Riverpod, Material 3, `shared_preferences`, `flutter_native_splash`, Flutter widget tests

**Spec:** `docs/mobile/specs/2026-10-14-ink-ledger-onboarding-and-store-type-design.md`

## Global Constraints

- Use the exact Ink Ledger tokens in the spec.
- Welcome is local convenience state, never authentication state.
- Do not add PageView, Lottie, Rive, Pinput or a tour package.
- Use owned local PNG artwork; decorative artwork must not enter accessibility traversal.
- Preserve all current authenticated session transitions.
- Support 360×640, keyboard-open layouts and 200% text scaling.

## Review Focus

- Preference read/write failure never blocks phone sign-in.
- A first install sees Welcome once; a returning signed-out install does not.
- Signing out does not reset the welcome preference.
- Large text and keyboard visibility collapse illustration before controls overflow.
- Reduced-motion users do not receive large sliding transitions.

---

### Task 1: Add Ink Ledger theme tokens

**Files:**
- Create: `store/app/lib/core/theme/app_colors.dart`
- Create: `store/app/lib/core/theme/app_theme.dart`
- Modify: `store/app/lib/app.dart`
- Test: `store/app/test/core/theme/app_theme_test.dart`

**Interfaces:**
- Produces: `AppColors` constants and `AppTheme.light()`

- [ ] **Step 1: Write theme token tests**

Assert that `AppTheme.light().colorScheme` exposes primary `0xFF2457A7`, surface `0xFFFFFFFF`, scaffold background `0xFFF7F5F1`, ink `0xFF20242A`, and that filled buttons have a minimum height of at least 48.

- [ ] **Step 2: Run the theme test and verify failure**

Run: `cd app && flutter test test/core/theme/app_theme_test.dart`
Expected: FAIL because the theme files do not exist.

- [ ] **Step 3: Implement the focused theme files**

Define constants:

```dart
abstract final class AppColors {
  static const canvas = Color(0xFFF7F5F1);
  static const surface = Color(0xFFFFFFFF);
  static const raised = Color(0xFFF0EDE7);
  static const ink = Color(0xFF20242A);
  static const mutedInk = Color(0xFF555B63);
  static const action = Color(0xFF2457A7);
  static const actionContainer = Color(0xFFD9E5FF);
  static const copper = Color(0xFF8B4F32);
}
```

Build Material 3 component themes for inputs, cards, sheets, filled/outlined/text buttons, progress indicators and focus states. Replace the green `ColorScheme.fromSeed` in `app.dart` with `AppTheme.light()`.

- [ ] **Step 4: Run focused and smoke tests**

Run: `cd app && flutter test test/core/theme/app_theme_test.dart test/widget_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/core/theme store/app/lib/app.dart store/app/test/core/theme store/app/test/widget_test.dart
git commit -m "feat(ui): establish Ink Ledger theme"
```

### Task 2: Add native splash and brand mark

**Files:**
- Create: `store/app/assets/brand/ink_ledger_mark.png`
- Create: `store/app/flutter_native_splash.yaml`
- Modify: `store/app/pubspec.yaml`
- Generated: native Android/iOS splash resources produced by the package command

**Interfaces:**
- Consumes: Ink Ledger canvas and action colors
- Produces: native splash using the same first-frame background as Flutter

- [ ] **Step 1: Add tooling and the splash configuration**

Add `flutter_native_splash: ^2.4.8` under `dev_dependencies` and register `assets/brand/`. Configure warm-stone `#F7F5F1`, the centered mark, and an Android 12 icon/background variant. Do not place copy in the image.

- [ ] **Step 2: Generate native resources**

Run: `cd app && dart run flutter_native_splash:create --path=flutter_native_splash.yaml`
Expected: Android and iOS launch resources are updated without errors.

- [ ] **Step 3: Verify platform resources and debug build**

Run: `cd app && flutter build apk --debug`
Expected: build succeeds and the produced APK contains the generated splash resources.

- [ ] **Step 4: Commit**

```bash
git add store/app/assets/brand store/app/flutter_native_splash.yaml store/app/pubspec.yaml store/app/pubspec.lock app/android app/ios
git commit -m "feat(onboarding): add Ink Ledger native splash"
```

### Task 3: Persist first-install welcome state

**Files:**
- Create: `store/app/lib/features/auth/data/onboarding_preferences.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Modify: `store/app/pubspec.yaml`
- Test: `store/app/test/features/auth/data/onboarding_preferences_test.dart`

**Interfaces:**
- Produces: `abstract interface class OnboardingPreferences` with `Future<bool> hasSeenWelcome()` and `Future<void> markWelcomeSeen()`

- [ ] **Step 1: Write preference contract tests**

Test missing key → `false`, marked key → `true`, and an injected throwing implementation so callers can safely fall back. Use the package's in-memory test support.

- [ ] **Step 2: Run the test and verify failure**

Run: `cd app && flutter test test/features/auth/data/onboarding_preferences_test.dart`
Expected: FAIL because the contract and implementation do not exist.

- [ ] **Step 3: Add the dependency and async implementation**

Add `shared_preferences: ^2.5.6`. Implement the interface with `SharedPreferencesAsync` and key `onboarding.welcome_seen.v1`. Expose it through a Riverpod provider so app-root tests can inject memory and throwing fakes.

- [ ] **Step 4: Run the preference tests**

Run: `cd app && flutter test test/features/auth/data/onboarding_preferences_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/pubspec.yaml store/app/pubspec.lock store/app/lib/features/auth/data store/app/lib/core/providers store/app/test/features/auth/data
git commit -m "feat(onboarding): remember first-install welcome"
```

### Task 4: Build the reusable onboarding shell and Welcome

**Files:**
- Create: `store/app/lib/features/auth/presentation/widgets/onboarding_scaffold.dart`
- Create: `store/app/lib/features/auth/presentation/welcome_page.dart`
- Create: `store/app/assets/illustrations/onboarding/welcome_shop.png`
- Modify: `store/app/pubspec.yaml`
- Modify: `store/app/lib/app.dart`
- Test: `store/app/test/features/auth/presentation/welcome_page_test.dart`
- Test: `store/app/test/features/auth/presentation/onboarding_root_test.dart`

**Interfaces:**
- Produces: `OnboardingScaffold`, `WelcomePage(onContinue: ...)`, and the signed-out welcome gate

- [ ] **Step 1: Write responsive Welcome tests**

Test exact headline/actions, both actions calling `markWelcomeSeen`, decorative art excluded from semantics, 360×640 rendering, 200% text rendering, and a preference write failure still continuing to phone entry.

- [ ] **Step 2: Run tests and verify failure**

Run: `cd app && flutter test test/features/auth/presentation/welcome_page_test.dart test/features/auth/presentation/onboarding_root_test.dart`
Expected: FAIL because the shell and page do not exist.

- [ ] **Step 3: Implement shell and app-root gate**

`OnboardingScaffold` owns safe areas, max width, scrolling, heading/copy slots, optional illustration and keyboard-aware collapse. It must use `MediaQuery.viewInsetsOf(context).bottom` and `MediaQuery.textScalerOf(context)` rather than device-name breakpoints.

When `SessionSignedOut` is active, app root asynchronously reads the preference. Missing/false renders Welcome; true renders `PhoneSignInPage`. Both Welcome actions attempt to mark seen, ignore persistence failure after reporting it through debug logging, and reveal phone entry.

- [ ] **Step 4: Run foundation verification**

Run: `cd app && dart format --output=none --set-exit-if-changed lib test`
Expected: exit 0.

Run: `cd app && flutter analyze`
Expected: no issues.

Run: `cd app && flutter test test/features/auth test/widget_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/assets/illustrations/onboarding store/app/pubspec.yaml store/app/lib/app.dart store/app/lib/features/auth store/app/test/features/auth
git commit -m "feat(onboarding): add responsive first-install welcome"
```

## Phase Exit Gate

- [ ] Ink Ledger theme replaces the former green seed without breaking operational screens.
- [ ] Native splash and Flutter canvas have no visible white flash on a physical Android device.
- [ ] Welcome is shown once per installation and never blocks authentication.
- [ ] 360×640 and 200% text widget tests pass.
- [ ] Auth tests, analyzer and formatter pass.
- [ ] Run `graphify update .` and confirm it completes.
