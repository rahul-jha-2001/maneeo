# Product and Selling-Option Lifecycle Implementation Plan

> Execute, verify and commit one lettered task at a time. Use `superpowers:test-driven-development` per task.

**Spec:** [`../specs/2026-10-13-product-and-selling-option-lifecycle-design.md`](../specs/2026-10-13-product-and-selling-option-lifecycle-design.md)
**Status:** Implemented (B1–B3, F1–F4). There are no older clients, so the spec's old-client compatibility rules are dropped.

## Rulings

| # | Decision | Why | Cost if wrong |
|---|---|---|---|
| R1 | No old clients. On `PATCH /products/{id}` every existing option (has `id`) must carry explicit `is_active`; every existing option must be present. A missing `is_active` or an omitted existing option is `422`. | Strict contract, no accidental reactivation or silent removal. | One validation error to relax. |
| R2 | Options are never removed by omission or hard-deleted. They are only turned off. | One way to stop selling; ownership and history stay intact. | A never-used option cannot be erased, only hidden. |
| R3 | New options (no `id`) are always active. `is_active: false` on a new option is `422`. | Spec: "a newly created selling option is active". | Minor. |
| R4 | `DELETE /products/{id}` stays as an internal cleanup route (unchanged rules). The client stops calling it. | Spec allows internal cleanup. | None. |
| R5 | API returns one `selling_options` list (all options, active and inactive, each with `is_active` and `barcode`). `retired_selling_options` is removed. | Spec "one Ways to sell list"; no old clients. | Flutter mapping change (F1). |
| R6 | Inactive product: cannot be added to a bill, cannot be a line-option replacement target, cannot receive stock (`409 product_inactive`). Stock corrections stay allowed. Lines already on a draft stay and can be checked out. | Stock is real; blocking a waiting customer's bill is worse. | A deactivated product can still sell once from an existing draft. |
| R7 | Permission for deactivate/restore and option lifecycle is `catalog.write`. | Existing product-management permission. | None. |
| R8 | Barcode assignment `is_active` keeps its current meaning ("current assignment"). Product/option deactivation never touches it. | Spec: ownership persists through lifecycle. | None. |

## Tasks

- **B1 Product lifecycle (backend):** `is_active`/`deactivated_*` columns + migration; response exposes lifecycle; list defaults to active and `include_inactive` opts in; `POST /{id}/deactivate` and `/restore` with `If-Match` + `Idempotency-Key`; add-line, option replacement and stock receipt reject inactive products.
- **B2 Selling-option lifecycle (backend):** explicit `is_active` on update inputs, strict full-list rules (R1–R3), single `selling_options` response (R5), barcode ownership retained, at-least-one-active rule, atomic.
- **B3 Barcode resolution (backend):** `inactive_product` and `inactive_option` results; ownership checked before the shared catalogue; exact inactive option never falls back.
- **F1 Flutter domain and data:** `Product.isActive`, option mapping from one list, deactivate/restore repository calls, new resolution types.
- **F2 Inventory UI:** delete becomes deactivate, Inactive products view, scan-to-restore confirmation.
- **F3 Product form:** Ways to sell list with an active switch per option, one atomic save.
- **F4 Billing:** refuse inactive product and inactive option scans with the spec copy; guards on manual selection.

## Exit gate

Backend suite green, Flutter suite green, `flutter analyze` and format clean, `graphify update .`, spec acceptance scenarios 1–13 covered by tests.

## Completion

| Task | Commit |
|---|---|
| B1 Product lifecycle (backend) | `7752e13` |
| B2 Selling-option lifecycle (backend) | `9653d5f` |
| B3 Barcode resolution (backend) | `27cad96` |
| F1 Flutter domain and data | `08eedfe` (its `inventory_page.dart` hunk was invalid; repaired in F2) |
| F2 Inventory UI | `c430ea2` |
| F3 Product form: Ways to sell | `a547edc` |
| F4 Billing | `0616851` |

### Acceptance scenarios

| # | Scenario | Covered by |
|---|---|---|
| 1 | Deactivate a stocked, billed product | `test_product_lifecycle` (stock kept, hidden from list, existing draft line still checks out) |
| 2 | Inventory scan, cancel, no change | `product_lifecycle_flow_test` |
| 3 | Inventory scan, confirm, same stock and options | `product_lifecycle_flow_test` |
| 4 | Billing scan of inactive product adds nothing, restores nothing | `billing_workspace_controller_test`, `billing_page_test` |
| 5 | Option off: barcode still owned, not sellable | `test_inactive_barcode_resolution`, `test_option_lifecycle` |
| 6 | Option on again: same id and barcode | `test_option_lifecycle`, `ways_to_sell_lifecycle_test` |
| 7–9 | One stock pool; box deducts 12, sack deducts 25,000 g | Existing fixed/measured pricing and checkout tests (`test_billing`, `test_checkout`); no dedicated Choco Pie or cigarette fixtures |
| 10–11 | Generic code opens the option card; exact pack code adds one pack | Phase E scanning tests |
| 12 | Disabling every option is refused, nothing partial | `test_option_lifecycle`, `other_ways_section_test` |
| 13 | Stale version recovers without overwriting | `test_product_lifecycle`, `test_option_lifecycle`, form conflict tests |

Open items: device verification of the lifecycle flows; a way to correct a wrongly entered barcode (explicitly a future workflow in the spec).

### Follow-up review fixes

| Fix | Commit |
|---|---|
| Single active fixed option adds directly (any size) | `accc6a8` |
| Physical product deletion removed (route, service, Flutter) | `58293cb` |
| Deliberate Change barcode: backend (`PUT /products/{id}/barcode`, history kept) | `039a730` |
| Deliberate Change barcode: form action and confirmation | `1a9c076` |
| Option kind and pricing basis preserved through the form; default option in the lifecycle list | see `git log` (latest `fix(inventory): keep every option's kind…`) |

Barcode change semantics: an ordinary product or option save may add a first barcode or resend the saved one;
replacing or clearing it is `422 barcode_change_not_allowed`. The previous assignment is kept with who, when and
why (`changed` or `cleared`). A code that was changed away from becomes available to another product.
