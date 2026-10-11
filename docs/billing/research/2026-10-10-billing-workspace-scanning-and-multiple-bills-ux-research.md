# Billing Workspace, Scanning, and Multiple-Bill UX Research

> **Date:** 2026-10-10  
> **Purpose:** Define an evidence-backed everyday Billing workflow before revising the Billing workspace specification or implementation plan.  
> **Status:** Accepted and promoted into the Billing specification; physical-shop validation remains required.  
> **Mode:** Operate — repeated, one-handed counter work under interruption.

## Executive conclusion

The approved Billing Mode concept has the right structural idea: keep the camera, active-bill identity, recent bills, cart, total, product search, and checkout action on one working surface. It should be refined rather than replaced.

The strongest research-backed direction is:

- one unambiguous active bill, named and numbered, visible before every scan;
- a continuous camera scanner large enough to aim reliably, with torch and focus support;
- immediate visual, haptic, and optional audio feedback when an item is actually added;
- a visible cart that confirms the product, quantity, and price—not a transient toast alone;
- no modal interruption for ordinary whole-item scans;
- a focused bottom sheet only when a product needs a selling option or loose quantity;
- a recoverable unknown-barcode state offering **Create product**, **Assign to existing product**, and **Scan again**;
- a persistent manual-search fallback, including products without barcodes;
- three recent bills available as direct targets and an **All bills** sheet for the rest;
- explicit bill switching with scanner input paused across the transition; and
- server-backed draft persistence, clear retry states, and no promise of offline billing.

Desk research can establish strong patterns, but it cannot prove that a camera-to-cart ratio or bill-switching layout is optimal for Indian small-shop operators. The final layout must be validated on the target Android phone with real packaged goods, loose products, interruptions, and at least three simultaneous bills.

## Research-backed screen previews

These mockups apply the recommendations in this document while preserving the approved Billing Mode visual direction. They are now normative visual and interaction references through the Billing specification.

1. [Ready to scan](../assets/research-backed/workspace/01-ready-to-scan-v1.png)
2. [Confirmed item added](../assets/research-backed/workspace/02-item-added-v1.png)
3. [Loose-product quantity](../assets/research-backed/workspace/03-loose-quantity-v1.png)
4. [Unknown-barcode recovery](../assets/research-backed/workspace/04-unknown-barcode-v1.png)
5. [All open bills](../assets/research-backed/workspace/05-open-bills-v1.png)
6. [Safe bill-switch transition](../assets/research-backed/workspace/06-switching-bills-v1.png)
7. [Camera permission denied](../assets/research-backed/workspace/07-camera-denied-v1.png)

The product photographs and barcodes are illustrative. Implementation must use the real camera feed, catalog data, bill state, and scanned barcode value.

## Current product baseline

The existing implementation already provides important foundations:

- compact embedded camera scanner;
- haptic and click feedback on barcode detection;
- a 1.5-second same-value scan gate;
- whole-item direct add;
- loose-product quantity sheet;
- manual product search;
- multiple server-backed draft bills;
- quantity increment, decrement, direct edit, and line removal;
- network, version-conflict, camera-error, and permission-denied states; and
- idempotent bill mutations.

The current UI still leaves several usability risks:

- bills are hidden in a dropdown containing only bill numbers;
- a successful scan has no durable `Added …` confirmation or highlighted cart line;
- the camera feedback occurs before the backend confirms that the product was added;
- unknown barcodes only produce `Product not found`;
- a bill switch can be visually subtle while the camera remains live;
- the current scan handler receives a `Bill` captured during widget build rather than an explicit scan-session identity;
- the loose-quantity flow does not keep the scanned product and active bill visible enough;
- camera permission failure tells the user to open settings but offers no direct settings action; and
- checkout and cancel are adjacent routine-looking actions even though cancellation is destructive.

These are the gaps this research addresses. It does not replace the separate checkout and settlement design.

## Evidence and product implications

### 1. Scanning should add directly when no decision is required

Shopify documents barcode scanning as a fast way to add products to the cart during checkout. Its integrated scanner shows product information and adds the item after a successful scan; repeated units can be added by rescanning or by using quantity controls. Square likewise supports adding by item grid, barcode, search, or preselected quantity, while opening item details only when variations or modifiers require a decision.

Sources:

- [Shopify: Barcode scanners](https://help.shopify.com/en/manual/sell-in-person/hardware/barcode-scanners)
- [Shopify: Using the integrated POS Go scanner](https://help.shopify.com/en/manual/sell-in-person/hardware/pos-go/using-pos-hardware)
- [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)

Implication:

- A known product with one whole-item selling option is added without a confirmation dialog.
- A product with multiple selling options or a non-whole quantity pauses scanning and opens the quantity sheet.
- Repeated units may be added by deliberately rescanning after the code leaves the frame or by using the visible `+` control.
- Do not show the quantity sheet for every product; it would turn the fastest path into repetitive data entry.

### 2. Detection and successful cart mutation are different events

Android recommends haptics as additional real-time sensory feedback and defines different feedback semantics for confirmation and rejection. NN/g's response-time guidance says the interface feels instantaneous around 0.1 seconds and that delays approaching one second need visible system response to preserve flow.

Sources:

- [Android: Accessibility foundations](https://developer.android.com/design/ui/mobile/guides/foundations/accessibility)
- [Android: Add haptic feedback to events](https://developer.android.com/develop/ui/views/haptics/haptic-feedback)
- [NN/g: Response-time limits](https://www.nngroup.com/articles/response-times-3-important-limits/)

Implication:

- On detection, immediately show a lightweight `Looking up…` state in the scan frame; do not play the final success signal yet.
- On confirmed add, use a short confirmation haptic, optional scanner beep, green scan-frame pulse, and a persistent highlighted cart row reading, for example, `Dettol Soap · Qty 2`.
- On rejection, use a distinct reject haptic and an inline recovery surface—not the same feedback as success.
- The cart line is the durable source of truth. A snackbar may supplement it but must not be the only confirmation.
- Aim to show detection response within 100 ms and confirmed item feedback within one second on the target phone and local network.

### 3. Continuous camera scanning needs bounded detection

Google ML Kit recommends limiting detection to expected barcode formats for speed, describes auto-zoom for distant codes, and notes the tradeoff between image resolution, scan distance, and latency. Its custom barcode API is appropriate when the product requires a custom embedded camera experience.

Source:

- [Google ML Kit: Scan barcodes on Android](https://developers.google.com/ml-kit/vision/barcode-scanning/android)

Implication:

- Keep the bundled, immediately available barcode model for a core Billing feature; first-use model download must not make the scanner silently inert.
- Configure only retail formats the product supports, rather than detecting every possible format.
- Use tap-to-focus, torch, and bounded auto-zoom where the camera package supports them.
- Process at most one accepted barcode at a time and ignore all detections while lookup or mutation is pending.
- A barcode remains locked while continuously visible. It becomes eligible again only after it has left the frame for the release interval or the cashier explicitly taps `+`.
- The scan frame must communicate `Ready`, `Looking up`, `Added`, `Needs quantity`, `Not found`, and `Could not add` states.

### 4. Search must remain available beside scanning

Shopify supports product search by barcode, SKU, title, variant, tags, vendor, and partial or out-of-order words. Its search layout keeps the cart visible, and the search result explains why a product matched. Square also treats barcode, keyword search, item grids, and categories as parallel ways to build a cart.

Sources:

- [Shopify: Searching for products in POS](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/inventory-management/searching-for-products)
- [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)

Implication:

- Keep a labeled `Search item` control in the sticky lower action area, not only an unlabeled icon in the top bar.
- Search by product name, barcode, and SKU; allow partial and out-of-order name matches when backend search supports them.
- Show product name, selling option or price, stock availability, and product image where present.
- Products without barcodes remain fully billable through search.
- Selecting a simple whole-item product adds it immediately; selecting a configurable or loose product opens the same quantity sheet used after scanning.

### 5. Unknown barcodes must preserve work and offer recovery

Shopify's barcode administration flow treats an unmatched code as recoverable: create a new product with the scanned code already filled, or assign the code to an existing product. Square also supports creating catalog items from a scanned GTIN and warns about duplicates.

Sources:

- [Shopify: Scanning barcodes in admin](https://help.shopify.com/en/manual/shopify-admin/scanning-barcodes)
- [Square: Create items by scanning barcodes](https://squareup.com/help/us/en/article/7992-automate-item-creation-with-square-for-retail)

Implication:

- Pause the scanner and open a compact `Barcode not found` bottom sheet.
- Preserve and display the scanned value.
- Offer `Create product`, `Assign to existing product`, and `Scan again`.
- `Create product` opens inventory entry with the barcode prefilled, then returns to the same bill and offers to add the created product.
- `Assign to existing product` is available only to a user with product-edit permission.
- A cashier without catalog permission sees `Ask owner to add product`, `Search item`, and `Scan again`; the app must not reveal a dead-end action.

### 6. Loose products require focused progressive disclosure

Square adds simple products directly but opens item details when variations or modifiers require a choice. This aligns with progressive disclosure: interrupt only when the next decision is genuinely required.

Sources:

- [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)
- [NN/g: Four principles to reduce cognitive load in forms](https://www.nngroup.com/articles/4-principles-reduce-cognitive-load/)

Implication:

- Pause the camera while the quantity sheet is open.
- Keep product image/name, selected active bill, selling-option choices, unit price, available stock, quantity, and computed line total visible.
- Default to the product's normal selling option, but do not invent a quantity.
- Provide unit-aware examples such as `e.g. 0.5 kg` and reject invalid precision inline.
- Use a numeric keyboard and retain entered data across recoverable network errors.
- `Add ₹<line total> to Bill #<number>` is clearer than the generic `Add to bill`.
- On success, close the sheet, highlight the added cart line, and resume scanning automatically.

### 7. Multiple active bills should behave like saved carts or open tickets

Shopify's recent carts let staff save a cart, serve another customer, resume it later, rename it, share it within the same store, and automatically remove it after successful checkout. Square open tickets can be created before or during a sale, named, noted, edited, and resumed. Loyverse similarly defines open tickets as orders that can be created, edited, saved, and completed later.

Sources:

- [Shopify: Managing recent carts](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/order-management/manage-recent-carts)
- [Square: Create and edit open tickets](https://squareup.com/help/us/en/article/5337-use-open-tickets-with-square)
- [Loyverse POS manual: Open tickets](https://help.loyverse.com/sites/default/files/loyverse-pos-manual-en.pdf)

Implication:

- Keep draft bills server-backed and available across authorized store devices; do not model them as temporary local tabs.
- Show up to three recently used bills as direct chips: `#24 · ₹420`, `#25 · ₹180`, `#26 · Empty`.
- The active chip has stronger shape, color, and a camera indicator; color alone is insufficient.
- `All bills` opens a bottom sheet ordered by most recently updated, showing optional name, bill number, item count, total, last activity, and staff/device where useful.
- Bills may be optionally named (`Ramesh`, `Counter 2`); bill number remains visible as the stable identifier.
- Starting a new bill preserves the current draft automatically and makes the new bill active.
- A successfully checked-out or cancelled bill disappears from the active list only after the server confirms the transition.
- Do not set an arbitrary low limit for open bills in the MVP. Instead, make large lists searchable later if real usage demonstrates the need.

### 8. Bill switching needs a hard scan-session boundary

Visibility of system status and error prevention are especially important because a successful scan into the wrong bill may look valid and be noticed only at checkout. Saved-cart systems prove the need for switching, but they do not remove the application's obligation to make the active target obvious.

Sources:

- [NN/g: Ten usability heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/)
- [NN/g: Preventing user errors](https://www.nngroup.com/articles/user-mistakes/)

Implication:

1. A scan starts with an immutable tuple: `scanSessionId`, `billId`, `barcode`, and `detectedAt`.
2. Tapping another bill immediately pauses new detections and invalidates the previous scan session.
3. If lookup for the old bill has not begun mutation, discard it after the switch.
4. If its mutation was already submitted, complete it against the captured old `billId`; never retarget it to the new bill.
5. Wait for the selected bill to load, then show `Now scanning into Bill #25` with a short haptic.
6. Resume the camera only after the new bill identity and cart are visible.

Do not require a confirmation dialog for every switch; that would punish a frequent action. Make the transition unmistakable through pause, selected-chip movement, bill-number banner, and cart replacement.

Do not support swipe-between-bills in the first version. A hidden horizontal gesture near the camera or cart is easy to trigger accidentally and gives weak evidence about the new scan target. Direct bill chips and the `All bills` sheet are explicit and discoverable.

### 9. Destructive actions must be separated from routine checkout

NN/g recommends confirmation before actions with serious, irreversible consequences, warns against overusing confirmations for routine actions, and advises spatially and visually separating destructive controls from benign or confirmatory controls.

Sources:

- [NN/g: Confirmation dialogs](https://www.nngroup.com/articles/confirmation-dialog/)
- [NN/g: Consequential options near benign options](https://www.nngroup.com/articles/proximity-consequential-options/)

Implication:

- Keep `Pay ₹<total>` as the sole large primary action.
- Move `Cancel bill` into the bill overflow menu rather than placing it beside payment.
- Confirm with specific copy: `Cancel Bill #24 and discard its 3 items?`
- The destructive button reads `Cancel Bill #24`, not `Yes` or `Confirm`.
- No confirmation is needed for scans or `+`/`−`; these are frequent and visibly reversible before checkout.
- Removing a line may use a brief undo affordance if the backend contract can support safe restoration; otherwise require a specific confirmation only where accidental removal proves common in testing.

### 10. Camera denial must degrade to search, not block Billing

Android recommends requesting camera access in context, explaining why it is needed, clearly marking the limited feature after denial, and keeping unaffected functionality usable.

Sources:

- [Android: Request runtime permissions](https://developer.android.com/training/permissions/requesting)
- [Android: Handle permission denial](https://developer.android.com/training/permissions/requesting.html#handle-denial)

Implication:

- Request camera permission when the user enters or explicitly enables scanning, with a short explanation that it is used to add products.
- If denied, replace the viewfinder with a bounded error panel offering `Allow camera`, `Open settings` when permanently denied, and `Search item`.
- The cart, bill switching, manual search, editing, and checkout remain usable.
- Recheck permission when Billing resumes; do not assume prior state.

## Recommended Billing workspace architecture

```text
┌─────────────────────────────────────┐
│ ←  BILLING MODE       Online     ⋮  │
│    Bill #24 · Ramesh · 3 items      │
├─────────────────────────────────────┤
│                                     │
│         LIVE CAMERA / SCAN          │
│       [ bounded scan frame ]        │
│                                     │
│   Scanning into Bill #24       ⚡   │
├─────────────────────────────────────┤
│ [#24 ₹420] [#25 ₹180] [#26 ₹0] All +│
├─────────────────────────────────────┤
│ Rice · 5 kg                    ₹310 │
│                       [−] 5 [+] [×] │
│ Cigarettes · 2                 ₹40 │
│                       [−] 2 [+] [×] │
│ Soap · 1                       ₹70 │
│                       [−] 1 [+] [×] │
├─────────────────────────────────────┤
│ 3 items   ₹420   [Search] [Pay ₹420]│
└─────────────────────────────────────┘
```

### Stable hierarchy

1. **Active identity:** bill number, optional name, item count, connectivity.
2. **Capture:** live camera, scan-state message, torch.
3. **Switching:** three recent bill chips, `All`, and `+`.
4. **Evidence:** cart lines with quantity and price.
5. **Commitment:** total, labeled search, and `Pay ₹<total>`.

The camera should occupy roughly one-third of a typical phone viewport in Scan mode, as the approved concept suggests. This is a prototype starting point, not a research-proven pixel ratio. Validate whether barcodes can be aimed comfortably while at least two cart lines and the total remain visible.

If the camera leaves too little cart space on smaller phones, add an explicit `Review bill` control that collapses the camera to a status strip. Do not auto-collapse it unexpectedly, and do not hide the scanner through an unlabeled gesture. Returning to `Scan` restores the live camera.

### Scanner-state copy

| State | Frame treatment | Persistent copy | Camera |
|---|---|---|---|
| Ready | Neutral frame | `Scanning into Bill #24` | Running |
| Detected | Amber progress | `Looking up barcode…` | Detection paused |
| Added | Brief green pulse | `Added Dettol Soap · Qty 2` | Resumes after feedback |
| Needs input | Sheet opens | `Choose quantity for Rice` | Paused |
| Unknown | Amber recovery sheet | `Barcode 890… is not in inventory` | Paused |
| Rejected | Red pulse | Specific recoverable reason | Paused until action/retry |
| Switching bill | Neutral skeleton | `Opening Bill #25…` | Paused |
| Camera unavailable | Error panel | Camera reason plus search fallback | Stopped |

## Recommended multiple-bill model

### Bill identity

Every draft has:

- immutable bill ID and human-readable bill number;
- optional short display name;
- item count and total;
- created and last-updated times;
- last-updating user/device where available; and
- version for optimistic concurrency.

The optional name is an aid, never the only identifier. Duplicate names are allowed because bill numbers remain unique.

### Recency and ordering

- Keep the current active bill first in the chip strip.
- Order the remaining visible chips by `updated_at` descending.
- Keep the same ordering in `All bills`, with the current bill pinned and clearly marked.
- A scan or cart mutation updates recency only after server success.
- Do not reorder chips while the user's finger is down or during the bill-switch animation.

### Empty bills

- Allow one empty active bill because it is the natural starting state.
- When `+` is tapped from an empty bill, switch to that existing empty bill instead of creating another empty bill.
- If multiple legacy empty drafts exist, show them in `All bills` and let the owner cancel them; do not silently delete server state.

### Cross-device changes

- A bill changed on another device reloads before further mutation.
- Explain the outcome: `Bill #24 changed on another device. Review the latest items.`
- Never silently replay an intended scan against a new bill version if doing so could duplicate an item.
- If a bill was completed elsewhere, remove it from active bills and switch to the most recently used remaining draft or create one only when none remains.

## Main interaction flows

### Known whole product

```text
Aim barcode
  → immediate detection state
  → lookup in active scan session
  → add to captured bill ID
  → confirmed haptic/beep
  → highlight product row and updated total
  → scanner ready
```

### Loose or configurable product

```text
Aim barcode or select search result
  → identify product
  → pause scanner
  → quantity/selling-option sheet
  → show computed line total
  → Add ₹X to Bill #N
  → highlight line and resume scanner
```

### Unknown barcode

```text
Aim barcode
  → lookup returns no product
  → pause scanner
  → Barcode not found
       ├─ Create product (prefilled code)
       ├─ Assign to existing product
       ├─ Search item
       └─ Scan again
```

### Switch bill during an interruption

```text
Tap Bill #25
  → pause detections and invalidate old scan session
  → load Bill #25
  → replace active chip, header, cart, and total together
  → announce Now scanning into Bill #25
  → resume scanner
```

### Start a new bill

```text
Tap +
  → if an empty draft exists, activate it
  → otherwise create draft on server
  → wait for confirmed bill number
  → show empty cart and Scanning into Bill #N
  → resume scanner
```

## Accessibility and physical-use requirements

- All interactive targets are at least 48 dp; frequent primary controls should be 56 dp where practical.
- Bill chips expose bill number, name, total, item count, and active state to accessibility services.
- Scanner status is announced without repeatedly flooding TalkBack on every camera frame.
- Sound is optional and follows device/user settings; haptic and visual feedback remain available.
- Green, amber, and red never communicate state without icon, label, or shape.
- Totals and quantities use tabular numerals.
- Do not use swipe as the only way to remove a line, switch bills, or expose actions.
- The bottom action row respects gesture-navigation and keyboard safe areas.
- Test outdoors and under dim shop lighting; torch remains a labeled accessible control.

## Explicitly deferred

- Offline billing or eventual offline mutation sync.
- Hardware-scanner-specific configuration.
- Product recommendations, favorites, category grids, or AI visual search in Billing.
- Split bills, merging bills, moving individual lines between bills, or partial checkout.
- Reservations of inventory for draft bills.
- Automatic cleanup policies for old drafts.
- Cross-store draft sharing.
- Concurrent real-time collaborative editing of one bill.
- Voice input.

These may be revisited after observing real counter behavior. They should not complicate the first Billing Mode implementation.

## Validation plan

Test the prototype with at least five small-shop owners or cashiers on the intended low- to mid-range Android hardware and a local-network backend. Use real products with reflective, damaged, small, and low-contrast barcodes.

### Required task script

1. Start an empty bill and scan ten distinct whole products.
2. Scan the same item twice intentionally.
3. Hold one barcode continuously in frame and verify that it adds once.
4. Add loose rice as `0.5 kg`, then edit it to `1.25 kg`.
5. Encounter an unknown barcode and recover through product creation or search.
6. Add a product without a barcode through search.
7. Maintain three active bills and switch among them during scanning.
8. Start switching immediately after a barcode is detected and verify which bill receives it.
9. Recover from a simulated network timeout without a duplicate line.
10. Deny camera permission and complete a bill using product search.
11. Cancel one draft without cancelling or changing another.
12. Proceed from the correct active bill into the approved checkout flow.

### Measures

- unassisted task completion;
- median time per ordinary whole-item scan;
- detection-to-visible-confirmation time;
- duplicate additions from a barcode held in frame;
- intentional repeated-scan success;
- wrong-bill additions;
- bill-switch taps and time;
- unknown-barcode recovery success;
- quantity and unit errors;
- network-retry duplicates;
- accidental destructive actions;
- camera-permission recovery; and
- cashier confidence after each multi-bill task.

### Prototype acceptance targets

- At least 90% unassisted completion across the core tasks.
- Zero additions to the wrong bill in the switching stress test.
- Zero duplicate additions when a barcode remains continuously in frame.
- At least 95% successful intentional second scans after the code leaves and re-enters the frame.
- Detection feedback begins within 100 ms; confirmed add feedback appears within one second at the median on the target setup.
- A recent bill is reachable in one tap; any other active bill in no more than two taps.
- Every participant can identify the active bill before scanning when asked.
- Every participant can recover from an unknown barcode without abandoning or losing the bill.
- No critical touch target is below 48 dp.
- No participant mistakes `Cancel bill` for checkout.

If a target fails, revise the specific interaction and run one bounded second test round. The approved layout should change only where observed behavior provides evidence.

## Recommended next documentation step

After review, promote the accepted decisions into the normative Billing specification:

1. add a `Billing workspace` interaction contract before checkout;
2. define scan-session and bill-switch concurrency rules;
3. define scanner, quantity, unknown-barcode, search, permission, and cross-device states;
4. update the Billing mockups only where the research requires a visible change; and
5. write one implementation plan covering Flutter UI, backend contract gaps, tests, and physical-device verification.

Do not begin implementation from this research document alone. The specification remains the source of truth once these choices are approved.
