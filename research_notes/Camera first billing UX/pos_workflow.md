# Camera-first retail POS workflow

## How do established mobile POS products handle scanning, cart visibility, open tickets, repeated scans, unknown items, and checkout transitions?

### Takeaway
A persistent camera with an adjacent or overlaid ticket is an established mobile-POS pattern, not an experimental interaction. The proposed camera-first workspace is well aligned with Loyverse in particular, but the cart must remain reachable during scanning and checkout must be a distinct, deliberate transition.

### Cited Findings
- Loyverse's built-in-camera sales flow keeps the scanning screen active after a successful scan. While it remains active, the cashier can scan another code, edit ticket items, add a customer, redeem points, or save/merge open tickets. Its reference screenshot places the camera and ticket list together, with Save and Charge actions available. — [Loyverse: Barcodes Scanning by Built-in Device Camera](https://help.loyverse.com/help/barcodes-scanning-built-device)
- Square treats scanning, keyword search, category browsing, and an item grid as parallel ways to build the same cart. If an item needs variations or modifiers, it opens item details rather than silently adding an ambiguous choice. — [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)
- Shopify reports that a successful product scan displays product information and adds the item to the cart. Repeated scans increase quantity, while quantity can also be adjusted manually. — [Shopify: Using POS hardware with POS Go](https://help.shopify.com/en/manual/sell-in-person/hardware/pos-go/using-pos-hardware)
- Square offers a configurable choice between consolidating identical items into one quantity-bearing line and showing every scan as a separate line. It also permits removal and quantity correction before checkout. — [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)
- Shopify distinguishes scan intent by context: scanning into the cart adds an item, while scanning with search focused searches instead. An unrecognized code produces an explicit error. — [Shopify: Troubleshooting the Socket Mobile 2D scanner](https://help.shopify.com/en/manual/sell-in-person/hardware/barcode-scanners/2d-pos-barcode-scanner/troubleshooting)
- For unmatched barcodes, Shopify's admin workflow offers two recovery actions: create a new product with the barcode prefilled, or assign it to an existing product. Loyverse similarly opens a new item card with the barcode prefilled when no match exists. — [Shopify: Scanning barcodes in the Shopify admin](https://help.shopify.com/en/manual/shopify-admin/scanning-barcodes); [Loyverse: Barcodes Scanning by Built-in Device Camera](https://help.loyverse.com/help/barcodes-scanning-built-device)
- Shopify recent carts and Square saved carts support interrupted service: the current sale can be set aside, identified by customer/name/note, recovered later, and then edited or charged. Shopify auto-saves a current cart after adding an item or customer; Square explicitly describes saved carts as a way to keep the line moving. — [Shopify: Managing recent carts](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/order-management/manage-recent-carts); [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)
- Loyverse open tickets are explicitly designed to manage several simultaneous orders. Its open-ticket list can be sorted by ticket name, total, last modification time, or employee and searched when long. — [Loyverse: How to Work with Open Tickets](https://help.loyverse.com/help/open-tickets)
- In Loyverse, Charge initiates payment; payment choice and cash tender are handled in a separate payment dialog, followed by a total/change summary and an explicit New Sale action. — [Loyverse: How to Make Sales](https://help.loyverse.com/help/make-sales)

### Inferences
- A full-screen camera with a persistent collapsed cart is a space-efficient adaptation of Loyverse's side-by-side camera-and-ticket design for a narrow Android phone.
- The collapsed cart should expose enough state to act as the durable ticket surface: active bill identity, item count, total, and the most recently changed line. A transient toast alone is not an adequate substitute.
- Repeated scans of the same unambiguous fixed product should increase the existing line quantity and animate/highlight that line. Products with multiple selling options or measured quantities should pause the rapid-scan flow and request a choice before mutation.
- Manual search must remain a first-class visible escape route because Square, Shopify, and Loyverse all preserve non-scan item lookup in the sales workflow.
- The unknown-barcode state should stop automatic rescanning of the same code and offer contextual recovery: search catalogue/internet, assign to an existing product, or create a product with the code already filled. It should not simply show an error and reactivate immediately.
- Checkout should expand or replace the cart and pause scanning. This matches the established separation between cart building and payment, while preventing an accidental scan from changing the amount being tendered.

### Gaps
- Vendor documentation describes workflows but does not publish comparative error-rate or transaction-time measurements for full-screen camera overlays versus split camera/cart layouts.
- The cited POS products target broader global markets. No authoritative source found in this pass measured these interactions specifically with Indian kirana workers, low-cost Android phones, noisy counters, or intermittent interruptions.

## What evidence supports keeping active bill identity, total, last-added item, and manual search visible during scanning?

### Takeaway
The exact four-field composition is a design inference rather than a vendor-published formula, but each field addresses a well-supported need: keep system state visible, give immediate feedback, support recognition instead of memory, and preserve an alternate item-entry path.

### Cited Findings
- Nielsen Norman Group's visibility-of-system-status heuristic says systems should keep users informed through appropriate feedback within a reasonable time. Immediate feedback reduces uncertainty and repeated actions caused by users not knowing whether the first action worked. — [NN/g: Visibility of System Status](https://www.nngroup.com/articles/visibility-system-status/)
- NN/g's recognition-over-recall guidance says relevant information and actions should remain visible or easily retrievable because recognition needs fewer memory cues than recalling state from scratch. — [NN/g: Memory Recognition and Recall in User Interfaces](https://www.nngroup.com/articles/recognition-and-recall/)
- Shopify shows product information after a successful scan and then adds it to the cart; this gives the cashier a visible way to verify what was recognized. — [Shopify: Using POS hardware with POS Go](https://help.shopify.com/en/manual/sell-in-person/hardware/pos-go/using-pos-hardware)
- Square's checkout supports barcode scanning and keyword/UPC/SKU search as parallel item-entry paths. — [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)
- Loyverse keeps the ticket available while its camera scanner remains open, allowing immediate item editing and customer/ticket operations without ending the scanning session. — [Loyverse: Barcodes Scanning by Built-in Device Camera](https://help.loyverse.com/help/barcodes-scanning-built-device)
- Loyverse makes open tickets recognizable using a name, total amount, last modification time, and employee, and provides search for larger lists. Square similarly allows a saved cart name, customer name, and note to aid retrieval. — [Loyverse: How to Work with Open Tickets](https://help.loyverse.com/help/open-tickets); [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)
- Shopify labels a recent cart that is open elsewhere with the responsible staff member and tracks carts as they are auto-saved, retrieved, and checked out. — [Shopify: Managing recent carts](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/order-management/manage-recent-carts)

### Inferences
- **Active bill identity** is essential when more than one draft exists. It prevents the cashier from relying on memory after an interruption or bill switch. Use both a short name/number and total so neighboring bills are visually distinguishable.
- **Total and item count** make the accumulated consequence of scanning continuously visible and let the cashier notice an implausible jump without opening the cart.
- **Last-added item** is the most useful immediate confirmation because it connects the physical object just scanned to the system result. Show name, selling option, quantity, price/line total, and a short success highlight; keep it until the next meaningful action rather than auto-hiding it like a toast.
- **Manual search** should remain visible as a labeled action because it is the recovery path for damaged, absent, or unrecognized barcodes. Hiding it in overflow would make a routine exception depend on recall.
- The collapsed cart peek should not be highly translucent over arbitrary packaging. Use an opaque or strongly scrimmed Ink Ledger surface so bill identity, totals, and feedback remain stable and readable against the changing camera feed.

### Gaps
- No source found establishes that the last-added row must remain visible for a particular number of seconds. Its persistence should therefore be validated in device testing with real scan cadence.
- No authoritative evidence found compares a chevron-only drawer affordance with a labeled `View bill` affordance in a retail scanner. The safest design is to make the whole peek tappable and expose an accessible label, not rely on the arrow alone.

## When should scanning pause, and what error-prevention signals are needed when switching bills or opening the cart?

### Takeaway
Pause whenever the user enters a mode where a scan is not intended to mutate the active bill: selling-option/quantity choice, unknown-item recovery, manual search input, expanded review, bill switching, checkout/payment, lifecycle backgrounding, or an unresolved request. Bill switching must be atomic and visibly confirmed before scanning resumes.

### Cited Findings
- Shopify demonstrates that barcode input has different consequences depending on focus: cart context adds an item; search context performs a search. This makes input mode a meaningful part of scan interpretation. — [Shopify: Troubleshooting the Socket Mobile 2D scanner](https://help.shopify.com/en/manual/sell-in-person/hardware/barcode-scanners/2d-pos-barcode-scanner/troubleshooting)
- Square opens an item-details screen when an item requires variations or modifiers, rather than automatically adding an incomplete configuration. — [Square: Build your customer's cart](https://squareup.com/help/us/en/article/8238-build-your-customer-s-cart-in-the-square-retail-pos-app)
- Shopify recent carts can be open on another device, do not support real-time collaborative editing, and may produce a copy when another device changes the same open cart. Shopify therefore exposes `Opened by` state rather than treating selection as invisible background state. — [Shopify: Managing recent carts](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/order-management/manage-recent-carts)
- Loyverse separates the open-ticket list from the active ticket, allows the cashier to select a ticket for editing/payment, and clears the sale screen after saving a ticket so a new order can start. — [Loyverse: How to Work with Open Tickets](https://help.loyverse.com/help/open-tickets)
- NN/g says immediate feedback helps users identify and correct errors and reduces duplicate activation when people are uncertain whether an action was registered. — [NN/g: Visibility of System Status](https://www.nngroup.com/articles/visibility-system-status/)
- NN/g identifies poorly differentiated options, adjacent actions, and lack of safeguards as common causes of unconscious slips. It recommends confirmation for destructive or high-consequence actions, but also warns that routine confirmation dialogs interrupt and slow workflows. — [NN/g: What the Erroneous Hawaiian Missile Alert Can Teach Us About Error Prevention](https://www.nngroup.com/articles/error-prevention/); [NN/g: Preventing User Errors](https://www.nngroup.com/articles/user-mistakes/)
- Android supports partial bottom sheets that can expand to full screen or be dismissed, and its bottom-sheet APIs provide a drag handle and state model for this progressive-disclosure pattern. — [Android Developers: Partial bottom sheet](https://developer.android.com/develop/ui/compose/components/bottom-sheets-partial); [Android Developers: ModalBottomSheet](https://developer.android.com/reference/kotlin/androidx/compose/material3/ModalBottomSheet.composable)

### Inferences
- Scanner pause should be controlled by explicit reasons rather than one boolean, so closing one overlay cannot accidentally resume scanning while another pause condition still exists.
- Expand-cart behavior should pause barcode analysis as soon as the gesture crosses the expansion threshold, not only after the animation finishes. Resume only after collapse completes and the active bill is settled.
- Bill switch sequence should be: pause scanner → persist/settle current mutations → select and load target bill → update prominent active-bill chip/header → give haptic and visual confirmation → resume. If loading fails, retain the old bill and do not resume into ambiguous state.
- A new scan should be ignored while a previous scan mutation is unresolved. On success, use a short haptic/audio cue plus a durable last-added row highlight. On failure, use a clearly different cue and keep the error/recovery action visible.
- Switching among ordinary draft bills should not trigger a confirmation dialog every time; that would slow the core workflow. Instead use strong identity, selected-state styling, a short transition, and preservation of the previous bill. Confirm only destructive operations such as canceling/clearing a bill or abandoning unsaved manual input.
- The expanded bill should use a downward chevron plus a persistent drag handle and a labeled/tappable header. Android back should collapse it before navigating away. The camera may remain visually behind it, but barcode analysis should be off.
- Checkout should present bill identity and amount again before payment. After successful payment, keep scanning paused until the success state is acknowledged and a new or existing draft is explicitly active.

### Gaps
- Official POS documentation does not state precisely when its camera detector is suspended behind sheets or payment screens; the pause rules above are error-prevention inferences from input-mode separation and established modal behavior.
- There is no public vendor evidence here for the optimal haptic/audio patterns or debounce interval. Those values require physical-device testing in noisy and quiet shop environments.
