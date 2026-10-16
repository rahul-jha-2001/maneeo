# Customers and Bill History Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship searchable Customers and Bills workspaces with one shared read-only Bill Details page.

**Architecture:** Deliver the feature through three reviewable phases. Phase A adds tenant-safe read APIs and aggregates; Phase B builds shared Flutter bill browsing and details; Phase C adds customer browsing, drill-down and Home navigation. Each phase must be independently committed and green before the next begins.

**Tech Stack:** FastAPI, SQLAlchemy async, PostgreSQL, Pydantic, Flutter, Riverpod, Material 3

**Spec:** `docs/customers-bills/specs/2026-10-16-customers-and-bill-history-design.md`

## Global Constraints

- The backend is authoritative and every read is scoped by the active store.
- Both workspaces require `billing.read`; do not add a new permission.
- Reuse `GET /api/v1/bills/{bill_id}` and one Flutter Bill Details page.
- Render historical lines only from bill snapshots, never current products.
- Do not add repayment, customer editing, exports, WhatsApp, or analytics.
- Home remains a data-free launcher.
- Work on one phase at a time; do not give one agent all three phases.

## Build order

1. [Phase A — Backend read contracts](2026-10-16-phase-a-customer-and-bill-read-api-plan.md)
2. [Phase B — Flutter Bills and shared Bill Details](2026-10-16-phase-b-flutter-bill-history-plan.md)
3. [Phase C — Flutter Customers and navigation](2026-10-16-phase-c-flutter-customers-plan.md)

## Cross-phase exit gate

- [ ] Backend verification script passes.
- [ ] Flutter focused suites pass after each phase.
- [ ] Full Flutter analysis and formatting pass after Phase C.
- [ ] Customers and Bills both open the same Bill Details widget.
- [ ] Store switching cannot retain another store's results or filters.
- [ ] Device verification covers 360 x 640, 200% text, Back navigation, loading,
      empty, error and pagination states.
- [ ] Update `docs/PROJECT_PROGRESS.md` only after all three phases are verified.

