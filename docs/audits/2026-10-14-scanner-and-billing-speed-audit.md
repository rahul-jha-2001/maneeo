# Scanner and Billing Speed Audit

**Date:** 2026-10-14  
**Scope:** Flutter camera detection through barcode resolution, bill mutation, bill rendering, and checkout; supporting FastAPI/PostgreSQL paths.  
**Method:** Static code-path audit. No production-like latency benchmark has been run yet, so this report separates confirmed structural costs from hypotheses that require measurement.

## Status update (2026-10-19) — partially superseded

This audit's **online-first draft path is superseded for Billing drafts** when `OFFLINE_DRAFTS_ENABLED` is enabled (default off pending physical-device sign-off). `LocalFirstBillingRepository` now reads and mutates drafts in a Drift projection plus an immutable outbox; each committed local mutation schedules coalesced draft sync without waiting for the network, and checkout preflight drains ordered outbox batches until the target bill is clear before the online checkout call. PostgreSQL remains authoritative for checkout, stock, and completed bills. With the flag off, the remote-first path described below still applies.

Consequences for the findings:

- **P0 busy-scan loss:** addressed in code by `ScanIntakeCoordinator` (one active plus one pending distinct barcode; busy admission before `ScanGate`) with automated tests. Physical-device behavior is **NOT RUN**.
- **P1 startup over-fetch and P1/P2 full-bill mutation payloads:** superseded for local-first draft flows, which read/write Drift and batch outbox operations. The remote contract described below remains for the flag-off fallback and bill history.
- **P2 broad rebuilds:** a widget-level scanner-identity baseline was recorded (`docs/billing/verification/2026-10-19-billing-scanner-performance.md`); no refactor was justified. Device frame/thermal profiling remains **NOT RUN**.
- **Measurement gate:** still open for device metrics. Only automated widget/unit evidence exists.

The guidance on backend atomicity, idempotency, camera-format tuning, and avoiding scanner-only caches remains valid. No physical-device performance claim is made here.

## Executive summary

The checkout transaction itself is sensibly implemented: product rows are locked in a deterministic order, stock is validated in a batch, and settlement, stock ledger entries, and bill completion commit atomically. Do not trade this correctness for speed.

The scanner-to-cart path has one correctness/throughput defect and two material scaling costs:

1. **P0 — a second barcode can be consumed and then discarded while the first scan is in flight.** The camera remains active during lookup/add. `ScanGate` accepts and locks the new code, while `BillingWorkspaceController.acceptDetection` rejects it because the status is not `ready`. If the new code remains visible, the gate continues suppressing it.
2. **P1 — opening Billing fetches up to 50 full bills, including every bill line.** The workspace needs recent-tab summaries and one active bill, not 50 complete carts.
3. **P1 at larger cart sizes — every line mutation returns, serializes, stores for idempotency, transfers, parses, and rebuilds the entire bill.** Repeated scans therefore grow progressively more expensive and produce cumulative O(n²)-style payload work over a long bill.

There is no latency instrumentation or performance regression suite, so optimization should begin by measuring the real device path before changing API contracts.

## Scope boundary: caching is a separate feature (historical)

> **Superseded 2026-10-19:** the on-device data feature now supplies cached catalogue/stock/embedding reads, and Billing drafts add a durable Drift working store plus outbox behind `OFFLINE_DRAFTS_ENABLED`. Scanner-only or product-only caches remain forbidden. The paragraph below records the original boundary.

This optimization phase must **not** introduce a scanner-only barcode cache, product cache, or independent freshness policy.

The planned on-device data feature will own caching as one coherent system. It will pull authoritative store data to the device, serve reads quickly, and periodically or conditionally revalidate it with the backend. That design must define:

- what product, barcode, selling-option, stock, and bill data is stored locally;
- cache ownership and store isolation;
- freshness/version markers and revalidation intervals;
- invalidation after local or remote mutations;
- foreground/resume and store-switch behaviour;
- stale-read behaviour when the backend disagrees;
- storage limits and eviction;
- the rule that the app remains online-first and the backend stays authoritative.

Until that feature is designed, the current two-request cold scan path remains acceptable. This audit may measure those requests, but it must not solve them with a one-off cache or a tightly coupled scan-and-add endpoint.

## Agreed repair set

| Order | Repair | Why | How |
|---|---|---|---|
| 1 | Busy-safe scan handoff | A second barcode can be acknowledged by the camera, discarded by billing, and then suppressed as a duplicate. This can lose an item during fast counter scanning. | Disable detection acceptance while scanner state is not `ready`, without updating `ScanGate`. Keep the controller guard as a second safety check and cover overlapping detections with controlled async tests. |
| 2 | Performance instrumentation | The code shows structural costs, but there are no device latency numbers. Without measurements, we cannot know whether the camera, network, database, JSON, or Flutter rendering dominates. | Add debug-only timestamps and response-byte measurements for detection, resolve, mutation, line-visible, scanner-ready, and Billing startup. Record p50/p95 on the physical phone. |
| 3 | Draft-summary API and lazy bill detail | Billing currently downloads as many as 50 complete carts just to render recent bill selectors. Startup cost grows with both bill count and line count. | Return compact `BillSummary` records from the list endpoint. Fetch the selected bill through the existing detail endpoint, then fetch other full bills only when selected. Start with a first page of about 10 summaries. |
| 4 | Smaller bill-mutation responses, only if measurements justify them | Every add/update/delete returns and stores the complete bill, so large carts become progressively more expensive. | Return bill metadata plus the changed line or removed line ID. Apply the delta in Flutter and retain an authoritative full-refetch fallback on conflict or merge failure. |
| 5 | Isolate Flutter rebuilds, only if frame profiling shows jank | Scanner status changes rebuild the full workspace even when the bill did not change. | Use Riverpod selectors/consumer boundaries so scanner, recent bills, cart, and action bar watch only their own state. Keep the camera widget identity stable. |
| 6 | Compact barcode SQL/response and camera-format tuning, only after profiling | These may save smaller amounts of time, but premature changes could complicate readable backend logic or reduce barcode compatibility. | Measure query counts and detector performance first; then optimize only the measured bottleneck while retaining tenant, activity, and barcode correctness checks. |

**Explicitly deferred (historical):** product/barcode on-device caching, periodic staleness checks, invalidation, eviction, and background/foreground synchronization. This boundary has since been superseded by the on-device snapshot feature and, for Billing drafts, the local-first outbox described in the status update above.

## Current critical path — remote-first fallback (flag off) and online checkout

```text
Camera frame
  -> MobileScanner decodes all enabled formats
  -> ScanGate accepts code and immediately emits haptic/sound
  -> GET /api/v1/barcodes/resolve?code=...
       -> barcode assignment lookup
       -> product lookup
       -> selling-options select-in load
  -> Flutter decides direct-add vs quantity sheet
  -> POST /api/v1/bills/{bill_id}/lines
       -> idempotency claim
       -> lock bill and load all lines
       -> selling-option lookup
       -> product lookup
       -> mutate or append line
       -> serialize and store full BillResponse
       -> commit
  -> Flutter parses full BillResponse
  -> replaces the bill in a 50-draft state list
  -> BillingPage, scanner panel, draft bar, cart, and action bar rebuild
  -> success haptic/sound
```

## Findings and required changes

### P0 — prevent the scanner from consuming codes while busy

**Evidence**

- `BarcodeScannerView._handleCapture` updates `ScanGate` before calling the page callback.
- `BillingWorkspaceController.acceptDetection` discards any call while status is not `ready`.
- `BillingScannerPanel` does not disable detection for `lookingUp` or `adding`; the camera remains live.
- `ScanGate` refreshes `lastSeenAt` on every rejected frame, so a continuously visible second code stays suppressed.

**Fix**

Add a busy-aware boundary before `ScanGate.accept`:

- pass `acceptDetections: state.scannerStatus == ScannerStatus.ready` into `BarcodeScannerView`;
- when false, ignore frames without modifying the gate;
- once ready, the next frame of the second barcode is accepted;
- keep controller-side rejection as defence in depth.

Do not queue arbitrary raw camera frames yet. A queue would need explicit semantics for bill switching, sheets, unknown products, and measured quantities.

**Required tests**

- A lookup is held with a `Completer`; barcode B appears while A is in flight; B is not locked out and is accepted when A finishes.
- Repeated frames of A still create one mutation.
- Switching bill/store while A is in flight does not add A or B to the wrong bill.

### P1 — load draft summaries, not 50 complete carts

**Evidence**

- `loadInitial()` requests `listDrafts(limit: 50)`.
- The backend list query eagerly loads `Bill.lines`, settlement, and customer for every returned bill.
- `BillListResponse` serializes each item as a full `BillResponse`.

**Fix**

Introduce a compact `BillSummary` list contract containing only:

- id, number, display name, status;
- total, version, timestamps;
- optionally line count.

On workspace entry:

1. fetch the first page of summaries (10 is enough for the initial screen);
2. fetch full detail only for the active bill;
3. fetch another bill only when selected;
4. keep the currently active full bill in workspace state;
5. keep cursor pagination for All bills.

This is more valuable than only changing 50 to 10, because the response shape is the dominant scaling problem.

**Required tests**

- list endpoint does not load or serialize bill lines;
- selecting a summary loads exactly one full bill;
- switching bills never mixes the previous bill's lines into the selected bill;
- version-changing responses replace the active bill detail.

### P1/P2 — stop returning the full bill for every line mutation

**Evidence**

- add, update, and delete line routes return `BillResponse`.
- add-line loads all existing lines, scans them in memory, recomputes the total over all lines, serializes every line, and stores that full JSON in the idempotency record.
- Flutter reparses all lines and replaces the full `Bill` after every mutation.

For small bills this is acceptable. For a bill with many distinct lines, response bytes, JSON work, idempotency storage, and rebuild work grow with the cart on every scan.

**Fix after measurement**

Define a mutation response containing:

- bill id, new bill version, total and updated timestamp;
- the created/updated line, or removed line id;
- a flag instructing the client to refetch if it cannot apply the delta.

The Flutter controller applies the delta to the active bill and preserves the full-refetch escape hatch for conflicts. The server must still lock the bill and keep its atomic/version/idempotency guarantees.

**Required tests**

- add merges the correct matching line or appends one line;
- delete removes exactly one line;
- totals and versions match a subsequent authoritative GET;
- idempotent replay returns the identical delta response;
- payload-size regression test at 1, 25, and 100 lines.

### P2 — reduce broad Flutter rebuilds

**Evidence**

`BillingPage` watches the entire `BillingWorkspaceState`. Lookup, adding, confirmation, and line replacement each publish state, rebuilding the page shell, scanner panel, recent bills, cart, and action bar. The scanner state appears to survive because the widget type/key is stable, but the surrounding rebuild work is unnecessary.

**Fix**

- split/select scanner state, draft summaries, active bill, and mutation state;
- move each major area into its own Riverpod consumer;
- keep the scanner widget identity stable;
- add Flutter DevTools frame profiling before and after; do not optimize solely from rebuild counts.

### P2 — make barcode resolution compact and reduce SQL round trips

**Evidence**

A known barcode is resolved with an assignment query, a product query, and a select-in query for every selling option. The response returns the full product because the Flutter sale decision needs all active options for generic codes.

**Fix options**

- for a pack-specific code, return a compact sale candidate because the target fixed option is already known;
- for a generic product code, continue returning active options needed by the quantity/choice sheet;
- consider joining assignment and product for the first lookup, but retain clear tenant and active-state checks;
- prove query-count and latency improvement before replacing the current readable query structure.

### P3 — tune camera work only after device profiling

The scanner currently does not restrict barcode formats. A retail subset (EAN-8, EAN-13, UPC-A/E, Code 128, and QR if QR remains a product-input requirement) may reduce native decoding work. This must be verified on the target phone because camera resolution, autofocus, lighting, and native detector behavior usually dominate.

The 1.5-second same-code cool-off is intentional duplicate protection. Do not simply reset it after success or the same barcode may be added repeatedly while still in frame. Test shorter windows using real scan movement before changing it.

## Existing choices to keep

- `ApiClient` owns one persistent `http.Client`; connections can be reused.
- Store barcode lookup has a partial unique `(store_id, code)` index for active assignments.
- Scan window cropping is already enabled.
- Bill mutations are versioned and idempotent.
- Checkout aggregates required stock per product, locks products in sorted order with one query, and commits settlement, stock, ledger, and bill completion atomically.
- Cart rows use `ListView.separated`, so off-screen row construction is bounded.

## Measurement gate

Before the P1 contract changes, add timing markers for:

| Metric | Start | End |
|---|---|---|
| Decode latency | camera capture callback | code accepted by gate |
| Resolve latency | before resolve request | parsed resolution |
| Mutation latency | before add-line request | parsed mutation response |
| Perceived scan latency | accepted detection | committed line visible |
| Scanner unavailable time | status leaves ready | status returns ready |
| Billing startup | page opened | active bill and scanner ready |
| Response size | HTTP response bytes | per endpoint and cart size |

Record p50, p95, and maximum on the physical phone over local Wi-Fi/USB and a realistic remote-latency simulation. Include repeated same-product scans, alternating products, a 100-line bill, measured quantity flow, unknown barcode, and a network retry.

## Recommended implementation order

1. Fix the P0 busy-scan loss and add deterministic async tests.
2. Add timing and request/response-size instrumentation behind a debug flag.
3. Add the draft-summary contract and lazy full-bill loading.
4. Re-measure on device with small and large bills.
5. If long bills still degrade, introduce bill-mutation delta responses.
6. Only then optimize SQL shape, provider rebuild boundaries, or camera formats where measurements justify them.
7. Design and implement on-device caching as its own next feature, using one shared freshness and invalidation model rather than scanner-specific caching.

Each numbered item should be a separate small plan and commit. None requires weakening ACID checkout, idempotency, bill versioning, or inventory validation.
