# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users

The primary users are small-shop owners and their staff operating the app during daily store work. A user signs into one phone at a time and may work as an owner, cashier, inventory worker, or a staff member with both cashier and inventory responsibilities.

## Product Purpose

The product gives a small shop one connected mobile workspace for product entry, stock management, barcode-assisted billing, and staff access. Success means a shopkeeper can move through routine counter and inventory work quickly, with little typing and without losing active bills or operational context.

## Positioning

The product combines barcode-first inventory and billing with support for real small-shop selling patterns, including products sold as whole units or in loose quantities. It is designed around the shop's daily operating flow rather than a generic analytics dashboard.

## Operating Context

- The app is used repeatedly throughout the working day on affordable Android phones.
- The device is normally online. When offline billing drafts are enabled (`OFFLINE_DRAFTS_ENABLED`), Billing is local-first: cached catalogue reads and draft create/edit/cancel work against a durable Drift projection plus an outbox, and committed local work syncs when connectivity returns. Checkout, payments, customer creation, stock deduction, inventory/product mutation, and authentication remain online-only; other local data is a performance cache rather than an offline operating mode.
- Billing may involve several active customer drafts that must remain intact while the user switches between them.
- Inventory work includes scanning known products, entering products without barcodes, adjusting stock, and selling stock in whole or loose quantities.
- Owners can manage store staff, pending access requests, roles, and suspension status.
- After the first daily opening, the app resumes the last permitted workspace. A fresh installation defaults to Billing.
- An active bill reopens to the same draft. Temporary dialogs and sheets are not restored after process death; their parent workspace is restored instead.

## Capabilities and Constraints

- Primary workspaces are Billing, Inventory, and Users.
- Navigation exposes only workspaces permitted by the active store membership.
- Store switching and account/settings actions belong outside the primary workspace destinations.
- If the last workspace is no longer permitted, the app opens the first available workspace.
- If the active store is no longer available, the app returns to store selection.
- Firebase phone authentication identifies users; PostgreSQL remains authoritative for profiles, stores, roles, permissions, products, inventory, and bills.
- The backend is authoritative. Flutter may cache read data for responsiveness. Billing provides local-first draft mutation and outbox synchronization behind the `OFFLINE_DRAFTS_ENABLED` flag (default off until physical-device sign-off); it never simulates checkout or stock deduction offline. Other domains remain remote, with visible retryable failures.
- The current redesign is limited to the logged-in daily-shop experience. Authentication and store onboarding remain functionally unchanged.
- Billing, inventory, and staff-management business rules already implemented by the backend must be preserved.

## Evidence on Hand

- Existing Flutter implementation under `lib/features/`.
- Existing backend contracts and tests in the sibling `backend` repository.
- Current implementation includes barcode scanning, loose-quantity sales, multiple active draft bills, atomic checkout, inventory ledger inspection, role-based navigation, and staff management.
- Automated Flutter evidence (2026-10-19): full suite **1,281 passed / 3 skipped**; focused scanner, billing, and offline suites **580 passed**. This is widget/unit evidence only.
- Physical Android verification of scanner lifecycle, camera recovery, TalkBack, predictive back, camera contention, and 200% text is **NOT RUN** — no device was attached. See `docs/billing/verification/2026-10-16-camera-first-billing-device-checklist.md`.
- Existing project documentation is stored in the workspace-level `docs` repository.
- No final visual identity, production screenshots, user-research recordings, or validated brand assets are currently established.

## Product Principles

1. Resume work instead of making users reconstruct context.
2. Keep frequent counter actions reachable with minimal taps and typing.
3. Make system status, active store, active bill, permissions, and mutation progress visible.
4. Prefer task-oriented workspaces over a generic dashboard.
5. Preserve backend authority and transaction safety even when optimizing interaction speed.

## Accessibility & Inclusion

The interface must use comfortably sized touch targets, readable type, clear status language, and color-independent state indicators suitable for quick use on affordable Android phones in busy shop environments.

## Language & Localization

- The app ships in English today. Localization into the 22 scheduled languages of India is a roadmap item, delivered in waves; English remains the fallback for any missing string.
- Wave 1 (confirmed by the product owner): Hindi; Marathi and Gujarati; Tamil, Telugu, Kannada and Malayalam; Bengali, Odia and Assamese. Later waves, the exact order and the remaining languages are undecided.
- Many users read little or mix English with a local script. Primary actions should pair icons with short labels, numerals and units must be unambiguous, and spoken prompts are a possible later addition (undecided).
- Domain terms (stock, bill, pack, draft, credit, UPI, staff, owner) need an agreed glossary that states which terms are translated and which stay in English or transliterated. The glossary does not exist yet.
- Urdu, Kashmiri and Sindhi are right-to-left; layouts built from now on should not assume left-to-right.
