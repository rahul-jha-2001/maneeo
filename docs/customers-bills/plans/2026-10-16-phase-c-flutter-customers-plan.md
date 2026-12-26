# Phase C: Flutter Customers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the credit-first Customers workspace and customer drill-down using the shared bill history components.

**Architecture:** Expand `CustomerRepository` with list/detail reads and model customer summaries separately from checkout identity. A Riverpod controller owns directory query/pagination; Customer Details reuses `BillingRepository.listBills(customerId: ...)` and the Phase B `BillDetailsPage`.

**Tech Stack:** Flutter, Dart, Riverpod, Material 3, flutter_test

**Spec:** `docs/customers-bills/specs/2026-10-16-customers-and-bill-history-design.md`

## Global Constraints

- Require `billing.read` and reset all state on store change.
- Customer summaries are read-only; no edit/create/repayment action.
- Amounts remain integer paise.
- Customer Details must reuse the Phase B bill card/detail route.
- Home must not fetch customer data.

## Review Focus

- Customers with zero credit must not look overdue.
- Null last-purchase dates must sort/render without failure.
- Rapid search/filter changes must discard stale results.
- Very large credit amounts and long names must remain readable.
- Customer Details must not expose another store's cached bills after switching.

---

### Task 1: Customer summary domain and repository

**Files:**
- Create: `store/app/lib/features/customers/domain/customer_summary.dart`
- Modify: `store/app/lib/features/billing/data/customer_repository.dart`
- Modify: `store/app/lib/features/billing/data/remote_customer_repository.dart`
- Test: `store/app/test/features/customers/data/remote_customer_repository_test.dart`

**Interfaces:**
- Produces: `CustomerDirectoryQuery`, `CustomerSummary`, `CustomerPage`
- Produces: `CustomerRepository.listCustomers(...)`
- Produces: `CustomerRepository.getCustomerSummary(String customerId)`
- Preserves: checkout `lookupByPhone`

- [ ] **Step 1: Write failing JSON/query mapping tests**
- [ ] **Step 2: Run tests and confirm failure**
- [ ] **Step 3: Implement typed models and remote reads**
- [ ] **Step 4: Verify and commit**

Commit: `feat(customers): add directory read models`

---

### Task 2: Customer-directory controller

**Files:**
- Create: `store/app/lib/features/customers/application/customer_directory_state.dart`
- Create: `store/app/lib/features/customers/application/customer_directory_controller.dart`
- Test: `store/app/test/features/customers/application/customer_directory_controller_test.dart`

**Interfaces:**
- Produces: `customerDirectoryControllerProvider`
- Produces intents: `loadInitial`, `setSearch`, `setCreditState`, `setSort`, `loadMore`, `retry`

- [ ] **Step 1: Write debounce, filter, pagination and stale-response tests**
- [ ] **Step 2: Run tests and confirm failure**
- [ ] **Step 3: Implement the state machine**
- [ ] **Step 4: Verify and commit**

Commit: `feat(customers): manage customer directory state`

---

### Task 3: Customers list and credit-first cards

**Files:**
- Create: `store/app/lib/features/customers/presentation/customers_page.dart`
- Create: `store/app/lib/features/customers/presentation/customer_credit_card.dart`
- Test: `store/app/test/features/customers/presentation/customers_page_test.dart`

**Interfaces:**
- Consumes: `customerDirectoryControllerProvider`
- Produces: customer card tap navigation

- [ ] **Step 1: Write list-state, sort/filter, semantics and overflow tests**
- [ ] **Step 2: Run tests and confirm failure**
- [ ] **Step 3: Build the Ink Ledger customer directory**
- [ ] **Step 4: Verify at 360 x 640 and 200% text in widget tests**
- [ ] **Step 5: Commit**

Commit: `feat(customers): add credit-first customer directory`

---

### Task 4: Customer Details and shared bill navigation

**Files:**
- Create: `store/app/lib/features/customers/presentation/customer_details_page.dart`
- Reuse: `store/app/lib/features/billing/presentation/history/bill_history_card.dart`
- Reuse: `store/app/lib/features/billing/presentation/history/bill_details_page.dart`
- Test: `store/app/test/features/customers/presentation/customer_details_page_test.dart`

**Interfaces:**
- Produces: `CustomerDetailsPage(customerId: String, initialSummary: CustomerSummary?)`

- [ ] **Step 1: Write summary, customer-filtered bill and navigation tests**
- [ ] **Step 2: Run tests and confirm failure**
- [ ] **Step 3: Build summary and newest-first customer bill history**
- [ ] **Step 4: Confirm the same Bill Details widget opens from both workspaces**
- [ ] **Step 5: Commit**

Commit: `feat(customers): add customer credit history details`

---

### Task 5: Home entry and final Flutter gate

**Files:**
- Modify: `store/app/lib/features/home/presentation/home_page.dart`
- Modify: `store/app/lib/app.dart`
- Modify: `store/app/test/features/home/presentation/home_page_test.dart`
- Modify: `docs/PROJECT_PROGRESS.md`

**Interfaces:**
- Produces: permission-aware `Customers` Home card and guarded route

- [ ] **Step 1: Add permission, route and data-free Home tests**
- [ ] **Step 2: Wire the Home card and workspace guard**
- [ ] **Step 3: Run focused Customers/Bills/Home suites**
- [ ] **Step 4: Run Flutter formatting, analysis and the full test suite**

Run:

```bash
dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test
```

- [ ] **Step 5: Perform physical-device verification**

Verify normal and 200% font scale, search keyboard, filter changes, pagination,
customer-to-bill navigation, Bills-to-detail navigation, Android Back, store
switch and permission loss.

- [ ] **Step 6: Update progress and commit**

Commit: `feat(customers): connect customer workspace to home`

