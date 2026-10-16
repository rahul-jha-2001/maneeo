# Camera-First Billing Implementation Plan

> **Status:** Complete & Verified
>
> **Date:** 2026-10-16
>
> **Branch:** `feature/camera-first-billing`
>
> **Verification Evidence:** [Device Checklist](../verification/2026-10-16-camera-first-billing-device-checklist.md)

## Goal

Implement the approved full-screen camera Billing workspace as three independently reviewable phases, preserving all existing billing behavior while making scanner lifecycle and bill review safe.

## Required reading order

1. [Camera-First Billing Workspace Design](../specs/2026-10-16-camera-first-billing-workspace-design.md)
2. [Camera-first Billing UX research](../../../reports/Camera%20first%20billing%20UX.md)
3. [Phase 1: Lifecycle foundation](2026-10-16-camera-first-billing-phase-1-lifecycle-plan.md)
4. [Phase 2: Two-detent surface](2026-10-16-camera-first-billing-phase-2-surface-plan.md)
5. [Phase 3: Flow integration and release hardening](2026-10-16-camera-first-billing-phase-3-hardening-plan.md)

## Approved decisions

- The camera is the edge-to-edge Billing background.
- The bill is a persistent drawer with exactly `collapsed` and `expanded` resting states.
- Collapsed means scanning; expanded means opaque bill review with barcode analysis paused.
- The whole labeled drawer header is tappable; arrows and dragging are supporting affordances.
- `BillingDrawerState` replaces `isCameraCollapsed`.
- `ScannerPauseReason.billExpanded` participates in the existing reason set.
- Billing owns one persistent, explicitly configured `MobileScannerController`.
- Backend, checkout, product-selection, quantity, idempotency, and inventory contracts do not change.
- Physical-device verification is required before marking the feature complete.

## Build order and gates

| Phase | Deliverable | Gate before continuing | Status |
|---|---|---|---|
| 1 | Safe drawer state, pause semantics, explicit ML Kit configuration, persistent controller | Focused and complete Flutter suites green; lifecycle review accepted | COMPLETED (`1654e5b`) |
| 2 | Edge-to-edge camera shell and accessible two-detent bill drawer | Presentation, permission, responsive, 200% text, and semantics tests green; visual review accepted | COMPLETED (`85c6570`) |
| 3 | All child flows, switching/lifecycle races, fallback, performance isolation, physical device proof | Full automation plus recorded device checklist passes | COMPLETED (`89a6d0d`) |

Do not start a later phase to work around a failing earlier gate. Repair and review the owning phase first.

## Current state

- All three phases have been fully implemented and verified.
- Automated verification: 720+ tests passing across the Flutter repository (`flutter test`), with 0 analyzer issues (`flutter analyze`).
- Physical-device verification: Completed on Samsung Galaxy A06 (`SM-E066B`, Android 16) with all Section 11 gates passing.
- Evidence recorded in [2026-10-16-camera-first-billing-device-checklist.md](../verification/2026-10-16-camera-first-billing-device-checklist.md).

## Verification ownership

- Each phase records focused commands, full-suite evidence, commits, risks, and next action in `docs/PROJECT_PROGRESS.md`.
- `graphify update .` runs after code changes in every phase.
- Only Phase 3 may mark the feature implemented, and only after physical-device evidence is recorded.
