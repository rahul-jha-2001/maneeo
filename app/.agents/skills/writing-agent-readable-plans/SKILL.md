---
name: writing-agent-readable-plans
description: Use when creating or revising technical specifications, architecture documents, implementation plans, or handoff documentation that another agent must execute without relying on chat history.
---

# Writing Agent-Readable Plans

## Overview

Create a version-controlled documentation chain that transfers intent, constraints, decisions, and executable work to a fresh agent. The handoff must stand alone: another agent should not need the original conversation or invent correctness-critical details.

**Core principle:** design explains what must be true; the implementation plan explains exactly how to make and verify it true.

## Required Workflow

1. Inspect existing specifications, plans, progress records, relevant code boundaries, and repository instructions.
2. Write back the understood outcome, constraints, assumptions, and success criteria. Resolve decisions that materially change the design.
3. For a new subsystem or architectural change, write and review the design specification before writing its implementation plan.
4. Ask the user to review the written specification. Do not treat conversational approval of the idea as approval of the file.
5. After specification approval, write the implementation plan using `superpowers:writing-plans` when available.
6. Ask how the user wants the plan executed. Do not start implementation merely because the plan exists.
7. Maintain a progress/handoff record during later execution.

## Document Contract

Use a linked set of focused Markdown files. Adapt names to the project, while preserving these responsibilities:

| Artifact | Required content |
|---|---|
| Entry point | Reading order, current status, document links, decisions, and next action |
| Product scope | Users, goals, workflows, included features, explicit exclusions, and success measures |
| Architecture | Components, responsibilities, dependencies, data flow, transaction boundaries, and failure handling |
| Data design | Entities, relationships, ownership, invariants, constraints, indexes, migrations, and retention |
| Interface contract | Operations or endpoints, authentication, inputs, outputs, errors, pagination, versioning, and idempotency |
| Integration strategy | Existing-client interaction, synchronization, conflict handling, compatibility, and rollout |
| Security design | Identity, authorization, tenant isolation, auditability, secrets, and abuse controls |
| Verification design | Unit, integration, concurrency, migration, security, smoke, and deployment checks |
| Implementation plan | Ordered tasks with exact files, steps, acceptance criteria, commands, and expected results |
| Progress handoff | Completed work, current task, evidence, open decisions, risks, and next exact action |

Small projects may combine documents only when all responsibilities remain easy to find. Never compress an architectural subsystem into a single vague plan.

## Specification Requirements

Record decisions explicitly, including:

- authoritative source of truth and ownership boundaries;
- domain invariants and data representations;
- atomic operations and concurrency behavior;
- retry, duplicate-request, and idempotency behavior;
- error categories and recovery behavior;
- compatibility with existing clients and stored data;
- observability, audit history, security, and privacy requirements;
- what is deliberately deferred.

Use diagrams only when relationships or sequences are materially clearer visually. Prose and tables remain the normative contract.

Before requesting review, scan for placeholders, contradictions, ambiguous requirements, stale file paths, broken links, and scope that is too large for one plan.

## Implementation Task Contract

Every task must be independently executable and use this shape:

```markdown
## Task N: [Outcome]

**Purpose:** [User-visible or architectural result]

**Prerequisites:**
- [Required prior task, decision, service, or schema]

**Files:**
- Create: `exact/path`
- Modify: `exact/path`
- Test: `exact/path`

**Interfaces and invariants:**
- Consumes: `[contract]`
- Produces: `[contract]`
- Preserves: `[business or safety invariant]`

- [ ] Step 1: Write a failing test for `[behavior]`.
- [ ] Step 2: Run `[focused command]` and confirm the expected failure.
- [ ] Step 3: Implement the smallest behavior satisfying the contract.
- [ ] Step 4: Run focused and relevant regression checks.
- [ ] Step 5: Update documentation and the progress handoff.

**Acceptance criteria:**
- [Observable requirement]
- [Important edge case]
- [Failure behavior]

**Verification:**
Run: `[exact command]`
Expected: `[specific result]`
```

Tasks must be dependency-ordered and small enough that an agent can complete and verify one before moving to the next. Include representative request/response, schema, or algorithm examples when an interface would otherwise require guessing.

## Handoff Contract

The entry point must tell a fresh agent:

1. what to read, in order;
2. which decisions are approved;
3. which implementation phase is active;
4. the last verified state and exact commands used;
5. known risks or unresolved decisions;
6. the next exact action;
7. whether coding is authorized.

Separate facts from assumptions. Include dates or commit identifiers for status claims that can become stale.

## Quality Gate

Before declaring documentation ready:

- [ ] A fresh agent can identify the goal and exclusions without chat history.
- [ ] Every correctness-critical invariant appears in the specification and relevant tasks.
- [ ] Interfaces, errors, ownership, transactions, and concurrency are unambiguous.
- [ ] Each task names exact files, prerequisites, steps, tests, commands, and expected results.
- [ ] Acceptance criteria describe observable outcomes rather than implementation activity.
- [ ] Reading order, status, and next action are explicit.
- [ ] The design specification has a distinct user-review gate before plan creation.
- [ ] The implementation plan has a distinct execution-approval gate before coding.

## Common Mistakes

| Mistake | Correction |
|---|---|
| One large document mixes intent, architecture, tasks, and status | Split by responsibility and link from one entry point |
| “Implement authentication” with no contract | Name flows, endpoints, errors, files, tests, and acceptance criteria |
| Correctness details left for the implementer | Decide them in the specification or mark them as blocking decisions |
| Plan describes only the happy path | Include validation, concurrency, retries, partial failure, and rollback |
| Verification says only “run tests” | Give exact commands and expected results |
| Agent begins coding after writing the plan | Stop at the execution-approval gate unless coding was explicitly requested |
