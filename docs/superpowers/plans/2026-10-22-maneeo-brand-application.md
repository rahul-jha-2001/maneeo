# Maneeo Brand Application Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply the approved Maneeo Cooperative Countermark identity to the Flutter app and produce reusable Android and website brand assets without changing runtime identifiers or business behavior.

**Architecture:** Keep brand truth in a small `core/brand` boundary and source vectors under `assets/brand/maneeo/`. Generate raster/platform assets deterministically from those sources, then map the approved palette through the existing `AppColors`/`AppTheme` layer so screens inherit the identity without per-screen restyling.

**Tech Stack:** Flutter/Material 3, Dart widget tests, SVG source assets, Android/iOS platform resources, `flutter_native_splash`.

**Spec:** `docs/mobile/specs/2026-10-22-maneeo-brand-application-design.md`

## Global Constraints

- Brand spelling is exactly `Maneeo` in display names and `maneeo` in the wordmark.
- The mark remains an ambiguous continuous `m`/elephant; no literal facial or religious features.
- Light-only palette: `#F7F3E9`, `#FFFFFF`, `#246B45`, `#DCEBDF`, `#D8892B`, `#242722`.
- Preserve `applicationId`, Firebase identifiers, Dart package name, database identity, APIs, localization behavior, and all business flows.
- Maintain 48×48 minimum touch targets, readable contrast, and colour-independent state communication.

## Review Focus

- Small launcher/notification sizes must preserve the `m` silhouette and orange countermark without closing negative space.
- Android 12 adaptive masks must not clip the mark at circle, squircle, rounded-square, or teardrop crops.
- The green primary must retain sufficient contrast with white text and pale containers at normal text sizes.
- Locale changes and 200% text must not cause a brand lockup to steal space from operational labels.
- Existing tests that assert the former blue/copper tokens must fail for the intended reason and be updated to the approved palette—not weakened.

---

### Task 1: Deterministic brand source and Flutter boundary

**Files:**
- Create: `store/app/assets/brand/maneeo/exact/maneeo-mark-exact.svg`
- Create: `store/app/assets/brand/maneeo/exact/maneeo-wordmark-exact.svg`
- Create: `store/app/assets/brand/maneeo/exact/maneeo-mark-monochrome-exact.svg`
- Create: `store/app/lib/core/brand/app_brand.dart`
- Create: `store/app/lib/core/brand/maneeo_mark.dart`
- Create: `store/app/test/core/brand/app_brand_test.dart`
- Modify: `store/app/pubspec.yaml`

**Interfaces:**
- Produces: `AppBrand.name`, `AppBrand.wordmark`, `AppBrand.markAsset`, `ManeeoMark(size, semanticsLabel)`.
- Consumes: exact geometry and palette from the approved spec.

- [ ] **Step 1: Write failing brand tests** asserting exact naming, asset paths, asset-bundle availability, mark semantics, and legibility at 24, 48, and 96 logical pixels.
- [ ] **Step 2: Run `flutter test test/core/brand/app_brand_test.dart`** and verify failure because the brand boundary/assets do not exist.
- [ ] **Step 3: Reconstruct the symbol and wordmark as clean SVG geometry** and implement the minimal brand constants/widget without generated-board pixels.
- [ ] **Step 4: Run the focused test** and verify it passes.
- [ ] **Step 5: Commit** `feat: add Maneeo brand primitives`.

### Task 2: Maneeo colour and component system

**Files:**
- Modify: `store/app/lib/core/theme/app_colors.dart`
- Modify: `store/app/lib/core/theme/app_theme.dart`
- Modify: `store/app/lib/features/home/presentation/home_page.dart`
- Modify: direct `AppColors.copper*` consumers under `store/app/lib/features/`
- Modify: `store/app/test/core/theme/app_theme_test.dart`
- Modify: `store/app/test/features/home/presentation/home_page_test.dart`

**Interfaces:**
- Consumes: Task 1 `ManeeoMark` and brand palette.
- Produces: Maneeo Material `ColorScheme`, `AppColors.accent`, `AppColors.accentContainer`, and branded home header.

- [ ] **Step 1: Change tests first** to assert exact palette values, primary/on-primary contrast intent, renamed accent tokens, stable minimum targets, and one restrained home-header brand mark at large text scale.
- [ ] **Step 2: Run focused theme/home tests** and verify failures against the existing blue/copper system.
- [ ] **Step 3: Implement palette/token migration and home-header application** while keeping navigation and workspace layout unchanged.
- [ ] **Step 4: Run focused tests** and verify all pass at default and 200% text scale.
- [ ] **Step 5: Commit** `feat: apply Maneeo visual system`.

### Task 3: Platform name, launcher and splash assets

**Files:**
- Create/modify: `store/app/android/app/src/main/res/mipmap-*/ic_launcher.png`
- Create: `store/app/android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`
- Create: `store/app/android/app/src/main/res/drawable/maneeo_launcher_foreground.xml`
- Create: `store/app/android/app/src/main/res/drawable/maneeo_notification.xml`
- Modify: `store/app/android/app/src/main/AndroidManifest.xml`
- Modify: `store/app/ios/Runner/Info.plist`
- Create: `store/app/assets/brand/maneeo/android/maneeo-splash.png`
- Create: `tools/brand/generate_android_brand_assets.sh`
- Modify: `store/app/flutter_native_splash.yaml`
- Modify: `store/app/lib/app.dart`
- Test: `store/app/test/core/brand/app_brand_test.dart`

**Interfaces:**
- Consumes: Task 1 master SVG geometry.
- Produces: reproducible platform rasters/vectors and visible application name `Maneeo`.

- [ ] **Step 1: Extend failing tests** to assert `MaterialApp` uses `AppBrand.name`, required generated raster dimensions exist, and adaptive safe-zone metadata is present.
- [ ] **Step 2: Run the focused tests** and verify the existing `Maneeo`/placeholder assets fail expectations.
- [ ] **Step 3: Add a deterministic generation script and generated resources**, update visible Android/iOS names, splash config, and `MaterialApp.title`; do not change bundle/application IDs.
- [ ] **Step 4: Regenerate native splash resources and run focused tests**.
- [ ] **Step 5: Build a debug APK** and inspect circle/squircle adaptive-icon crops plus the light splash on an attached emulator/device when available.
- [ ] **Step 6: Commit** `feat: brand platform surfaces as Maneeo`.

### Task 4: Website-ready exports and durable design truth

**Files:**
- Reuse: `store/app/assets/brand/maneeo/exact/` as the only vector source
- Generate future website favicons from the exact mark without committing a second set of vector masters
- Create: `app/DESIGN.md`
- Create: `app/.impeccable/design.json`
- Modify: `app/PRODUCT.md`

**Interfaces:**
- Consumes: shipped Task 1–3 implementation, not the aspirational concept board.
- Produces: website-ready asset pack and token-bearing design-system documentation.

- [ ] **Step 1: Generate web assets from the canonical exact vectors** and verify SVG view boxes, raster dimensions, and transparency without copying the masters into a documentation directory.
- [ ] **Step 2: Document the shipped system** including palette, mark ambiguity, usage constraints, light-only policy, typography, component/state rules, and provenance.
- [ ] **Step 3: Verify `DESIGN.md` and `.impeccable/design.json` agree with source tokens** and no deprecated placeholder asset remains referenced.
- [ ] **Step 4: Commit** `docs: record Maneeo design system`.

### Task 5: Full verification and visual review

**Files:**
- Modify only files required by verified failures.

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces: analyzer/test/build evidence and Android screenshots for finish review.

- [ ] **Step 1: Run `dart format --set-exit-if-changed lib test`** from `app/`.
- [ ] **Step 2: Run `flutter analyze`** and require `No issues found`.
- [ ] **Step 3: Run focused brand/theme/home/auth suites**, then full `flutter test`; report every failure.
- [ ] **Step 4: Run `flutter build apk --debug`** using the repository Flutter toolchain.
- [ ] **Step 5: Capture launcher, splash, welcome, home, and billing** at the attached phone class plus 200% text; verify contrast, clipping, target sizes, and operational hierarchy in one batch.
- [ ] **Step 6: Run the Impeccable finish reviewer** and apply any material fixes in one batch; recapture and re-review.
- [ ] **Step 7: Run `graphify update .`** from the workspace root.
- [ ] **Step 8: Commit** `test: verify Maneeo brand application`.
