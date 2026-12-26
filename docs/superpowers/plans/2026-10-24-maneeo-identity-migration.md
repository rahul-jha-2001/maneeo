# Maneeo Identity Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove legacy project identity and consistently name the undeployed product Maneeo across Flutter, native applications, backend metadata, tooling, and current documentation.

**Architecture:** Treat Maneeo as the product name, `maneeo` as the Dart/Python package identity, `app/` as the mobile workspace, and `com.maneeo.app` as both native bundle identifiers. Preserve domain-language uses of “unknown” and record Firebase as an external configuration regeneration step rather than fabricating credentials.

**Tech Stack:** Flutter/Dart, Android/Kotlin/Gradle, iOS/Xcode, Python/FastAPI/uv, Firebase, Graphify.

**Spec:** Approved conversation contract dated 2026-10-24.

## Global Constraints

- Product and display name is exactly `Maneeo`.
- Flutter directory is `app/`; Dart package is `maneeo`; root widget is `ManeeoApp`.
- Android and iOS identifiers are exactly `com.maneeo.app`.
- Backend distribution and telemetry service name is `maneeo-backend`.
- Preserve semantic domain uses such as unknown product, barcode, unit, encoding, and store type.
- Never invent replacement Firebase credentials; make stale configuration explicit and document regeneration.

## Review Focus

- No `package:unknown` import may remain after the Dart package rename.
- Native source paths and declared packages must agree with `com.maneeo.app`.
- Tests must still distinguish semantic “unknown” states from legacy identity.
- Developer commands and live documentation must use `app/`, not `app/`.
- Firebase initialization must not silently claim the old project is Maneeo.

---

### Task 1: Rename the Flutter workspace and Dart identity

**Files:**
- Rename: `unknown/` to `app/`
- Modify: `store/app/pubspec.yaml`, Dart sources, tests, and active scripts/docs
- Test: `store/app/test/widget_test.dart`

**Interfaces:**
- Produces: Dart package `maneeo` and root widget `ManeeoApp`

- [x] Rename the workspace and update `package:unknown` imports to `package:maneeo`.
- [x] Rename `UnknownApp` to `ManeeoApp` and set the Material title to `Maneeo`.
- [x] Run `flutter analyze` and the widget test from `app/`.

### Task 2: Rename native application identities

**Files:**
- Modify: `store/app/android/app/build.gradle.kts`, manifest, and Kotlin activity path
- Modify: `store/app/ios/Runner/Info.plist`, `store/app/ios/Runner.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces: Android/iOS application identity `com.maneeo.app`

- [x] Update Android namespace, application ID, label, Kotlin package, and source path.
- [x] Update iOS display name, bundle name, app identifier, and test identifiers.
- [x] Verify native config contains no legacy application or bundle identifier.

### Task 3: Rename backend and operational identity

**Files:**
- Modify: `store/backend/pyproject.toml`, lockfile, observability constants/tests, Compose and current backend docs

**Interfaces:**
- Produces: distribution and telemetry name `maneeo-backend`

- [x] Update backend package metadata and telemetry assertions.
- [x] Refresh the uv lockfile without changing dependency versions.
- [x] Run backend formatting/lint and focused observability tests.

### Task 4: Clean active documentation and external configuration boundaries

**Files:**
- Modify: root/current documentation and developer commands
- Create: Firebase setup note if required

**Interfaces:**
- Consumes: `app/`, `maneeo`, `com.maneeo.app`, `maneeo-backend`

- [x] Replace legacy identity in active docs while retaining historical claims where rewriting would be misleading.
- [x] Remove stale Firebase files or clearly mark regeneration commands for a new project.
- [x] Confirm only semantic or explicitly historical legacy terms remain.

### Task 5: Verify and refresh the project graph

**Files:**
- Modify: `graphify-out/`

**Interfaces:**
- Consumes: completed repository rename

- [x] Run Dart formatting, Flutter analysis, Flutter tests, and backend tests.
- [x] Run identity residue searches and inspect every remaining match.
- [x] Run `graphify update .` and verify the graph recognizes the `app/` workspace.
