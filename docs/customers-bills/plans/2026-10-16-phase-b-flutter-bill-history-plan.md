# Phase B: Flutter Bill History Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the newest-first Bills workspace and one reusable read-only Bill Details page.

**Architecture:** Extend `BillingRepository` with a history query object so filters remain typed and testable. A dedicated Riverpod controller owns pagination, search debounce and store reset. Bill Details fetches by ID and renders only the returned bill snapshot.

**Tech Stack:** Flutter, Dart, Riverpod, Material 3, flutter_test

**Spec:** `docs/customers-bills/specs/2026-10-16-customers-and-bill-history-design.md`

## Global Constraints

- Require `billing.read` through the existing workspace guard.
- Default order is newest bill first.
- Bill Details is shared with Phase C; do not create a customer-specific copy.
- Never query ProductRepository when rendering historical bill lines.
- Changing query/filter/store resets pagination and discards stale responses.

## Review Focus

- A late response from the previous store or filter must be discarded.
- Repeated load-more calls must not duplicate pages.
- Missing optional customer/settlement fields must render cleanly.
- Long customer names, bill totals and 200% text must not overflow.
- Android Back must return to the originating filtered list.

---

### Task 1: Typed bill-history repository contract

**Files:**
- Modify: `store/app/lib/features/billing/domain/bill.dart`
- Modify: `store/app/lib/features/billing/data/billing_repository.dart`
- Modify: `store/app/lib/features/billing/data/remote_billing_repository.dart`
- Test: `store/app/test/features/billing/data/remote_billing_repository_test.dart`

**Interfaces:**
- Produces: `BillHistoryQuery`
- Produces: `BillingRepository.listBills(BillHistoryQuery query) -> Future<BillPage>`
- Preserves: `listDrafts()` for the scanner workspace

- [ ] **Step 1: Write failing serialization and response tests**
- [ ] **Step 2: Run the focused repository test and confirm failure**
- [ ] **Step 3: Implement the query object and remote mapping**
- [ ] **Step 4: Verify repository tests and commit**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/data/remote_billing_repository_test.dart`

Commit: `feat(billing): add typed bill history reads`

---

### Task 2: Bill-history controller

**Files:**
- Create: `store/app/lib/features/billing/application/bill_history_state.dart`
- Create: `store/app/lib/features/billing/application/bill_history_controller.dart`
- Test: `store/app/test/features/billing/application/bill_history_controller_test.dart`

**Interfaces:**
- Produces: `billHistoryControllerProvider`
- Produces intents: `loadInitial`, `setSearch`, `setStatus`, `setMethod`, `setDateRange`, `loadMore`, `retry`

- [ ] **Step 1: Write state-machine tests**

Cover 300 ms search debounce, filter reset, loading/error/empty states, cursor
pagination, repeated load-more suppression, stale response rejection and store
change reset.

- [ ] **Step 2: Run tests and confirm failure**
- [ ] **Step 3: Implement the minimal controller**
- [ ] **Step 4: Verify and commit**

Commit: `feat(billing): manage bill history filters and pagination`

---

### Task 3: Shared Bill Details page

**Files:**
- Create: `store/app/lib/features/billing/presentation/history/bill_details_page.dart`
- Create: `store/app/lib/features/billing/presentation/history/bill_line_history_tile.dart`
- Test: `store/app/test/features/billing/presentation/bill_details_page_test.dart`

**Interfaces:**
- Produces: `BillDetailsPage(billId: String, initialBill: Bill?)`

- [ ] **Step 1: Write widget tests for cash, UPI, credit and cancelled bills**

Assert snapshot names/options/quantities/prices, customer identity, due date,
credit note, cash tender/change, loading/error and missing optional data.

- [ ] **Step 2: Run tests and confirm failure**
- [ ] **Step 3: Build the read-only page using Ink Ledger tokens**
- [ ] **Step 4: Prove ProductRepository is never called**
- [ ] **Step 5: Verify and commit**

Commit: `feat(billing): add shared historical bill details`

---

### Task 4: Bills workspace and Home entry

**Files:**
- Create: `store/app/lib/features/billing/presentation/history/bills_page.dart`
- Create: `store/app/lib/features/billing/presentation/history/bill_history_card.dart`
- Modify: `store/app/lib/features/home/presentation/home_page.dart`
- Modify: `store/app/lib/app.dart`
- Test: `store/app/test/features/billing/presentation/bills_page_test.dart`
- Modify: `store/app/test/features/home/presentation/home_page_test.dart`

**Interfaces:**
- Consumes: `billHistoryControllerProvider`, `BillDetailsPage`
- Produces: permission-aware `Bills` Home card and route

- [ ] **Step 1: Write list, filters, pagination, navigation and permission tests**
- [ ] **Step 2: Run tests and confirm failure**
- [ ] **Step 3: Build cards, search, filter sheet/chips and list states**
- [ ] **Step 4: Wire Home without triggering repository reads on Home itself**
- [ ] **Step 5: Verify Phase B and commit**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/application/bill_history_controller_test.dart test/features/billing/presentation/bill_details_page_test.dart test/features/billing/presentation/bills_page_test.dart test/features/home/presentation/home_page_test.dart`

Commit: `feat(billing): add bills history workspace`

