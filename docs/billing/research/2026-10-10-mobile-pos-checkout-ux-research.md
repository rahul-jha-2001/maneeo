# Mobile POS Checkout UX Research

> **Date:** 2026-10-10  
> **Purpose:** Establish an evidence-backed checkout flow before revising the Billing UI mockups or implementation plan.  
> **Status:** Research recommendation; requires validation with target shopkeepers.

## Executive conclusion

The rejected “Modern Khata Ledger” direction added visual identity at the expense of transaction speed, familiarity, and information hierarchy. A checkout used repeatedly at a busy counter should behave like an instrument, not a branded editorial surface.

The optimal direction for this product is a restrained Android-native flow with:

- one large, stable total;
- payment methods presented as immediately actionable choices;
- only the controls required by the chosen method;
- exact Cash prefilled, with suggested tender amounts and automatic change;
- a large UPI QR with an explicit pending state;
- customer details deferred until after payment for Cash and UPI;
- customer identity required before saving Credit;
- a success/change screen that stays visible until the cashier dismisses it; and
- large labeled controls rather than unfamiliar icon-only interactions.

Desk research supports this direction, but it cannot prove that a design is optimal for Indian small-shop operators. That requires a short moderated usability test with representative shopkeepers and measurable task outcomes.

## Research-backed screen previews

These previews apply the recommendations in this document:

1. [Payment selection](../assets/research-backed/01-payment-selection-v1.png)
2. [Cash tender](../assets/research-backed/02-cash-tender-v1.png)
3. [Cash change result](../assets/research-backed/03-cash-change-v1.png)
4. [UPI waiting](../assets/research-backed/04-upi-waiting-v1.png)
5. [Credit form](../assets/research-backed/05-credit-form-v1.png)
6. [Credit recorded](../assets/research-backed/06-credit-recorded-v1.png)

The QR shown in the preview is illustrative. The implemented app must generate a real amount-bound UPI payload with a unique transaction reference.

## Research sources and product implications

### 1. Proven POS systems use a short, staged payment sequence

Square describes the sequence as cart, payment method, payment recording, receipt choice, and a final confirmation. Shopify similarly separates cart, payment, receipt, and completion. Loyverse uses `Charge`, payment-method selection, tender entry, then a Total/Change summary.

Sources:

- [Square: Accept cash and other tender](https://squareup.com/help/us/en/article/5177-accept-cash-checks-and-other-tender)
- [Shopify: Accepting a cash payment](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/payment-management/cash-payments)
- [Loyverse: How to make sales](https://help.loyverse.com/help/make-sales)

Implication:

- Keep the bill, payment selection, payment-method detail, and completion feedback as distinct states.
- Do not combine customer form fields, Cash calculations, UPI QR, and Credit details into one long modal.

### 2. Progressive disclosure reduces form load

NN/g recommends showing only fields relevant to the current task and revealing additional fields based on prior choices. This is especially important on mobile, where interruption and limited space increase cognitive load.

Source:

- [NN/g: Four principles to reduce cognitive load in forms](https://www.nngroup.com/articles/4-principles-reduce-cognitive-load/)

Implication:

- The first checkout state shows only total and payment methods.
- Cash reveals tender and change.
- UPI reveals QR and payment status.
- Credit reveals customer and credit details.
- Optional customer capture for Cash/UPI moves to the post-payment receipt state.

### 3. Cash checkout should prefill exact tender and offer suggestions

Shopify pre-enters the exact order amount, offers suggested amounts, and allows manual tender entry. Lightspeed supports automatic exact-amount entry and smart suggestions. Loyverse also presents suggested cash amounts and a change summary.

Sources:

- [Shopify: Accepting a cash payment](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/payment-management/cash-payments)
- [Lightspeed: Processing payments](https://resto-support.lightspeedhq.com/hc/en-us/articles/360039214334-Processing-payments)
- [Lightspeed: POS payment configuration](https://k-series-support.lightspeedhq.com/hc/en-us/articles/1260804606610-Managing-and-understanding-POS-configurations)

Implication:

- Cash opens with the exact total already entered.
- Suggested amounts are computed from Indian denominations above the total, not hard-coded.
- Manual input remains available.
- Change is calculated live.
- The cashier still explicitly accepts the payment; choosing Cash alone does not complete the bill.

### 4. Change due must remain visible until acknowledged

Lightspeed presents a dedicated Change Due screen and requires the cashier to finish that state before returning to orders. This prevents a transient success animation from hiding the amount while the cashier is physically returning money.

Source:

- [Lightspeed: Processing payments](https://resto-support.lightspeedhq.com/hc/en-us/articles/360039214334-Processing-payments)

Implication:

- A Cash completion shows `Change ₹X` as the primary content.
- It does not auto-dismiss.
- `Done — next bill` is the primary action.
- When change is zero, the state reads `Exact cash received`.

### 5. Customer and receipt capture should not delay ordinary payment

Shopify makes customer attachment optional before checkout and handles digital receipt selection after payment. Square also collects phone/email for receipts after payment. Square can skip the receipt screen entirely in high-volume settings.

Sources:

- [Shopify: Customer management in POS](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/customer-management)
- [Shopify: Customer receipt selection](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/receipt-management/customer-receipt-selection)
- [Square: Receipt settings](https://squareup.com/help/us/en/article/8669-manage-receipt-settings-on-square-point-of-sale)

Implication:

- Cash and UPI do not show name or phone before payment by default.
- Their success screen offers `Add customer / share receipt` and `No receipt`.
- Credit is the exception because an outstanding balance without an identifiable customer is unsafe; phone and name are required before saving it.

### 6. Visible labels reduce memory and icon-interpretation errors

NN/g’s recognition-over-recall guidance recommends keeping available actions visible and labeled. Unfamiliar icon-only controls make users infer or remember meaning.

Sources:

- [NN/g: Recognition rather than recall](https://www.nngroup.com/articles/recognition-and-recall/)
- [NN/g: Ten usability heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/)

Implication:

- Use labeled `Cash`, `UPI`, and `Credit` controls.
- Icons support labels; they never replace them.
- Show the bill number and total on every payment state so the cashier does not remember them across screens.
- Avoid hidden gestures, accordion-only behavior, rotated labels, and decorative numbering.

### 7. Touch targets need to tolerate hurried one-handed use

Android recommends at least 48 by 48 dp focusable touch areas.

Source:

- [Android accessibility guidance](https://developer.android.com/guide/topics/ui/accessibility/views/apps-views)

Implication:

- Payment-method controls and the primary action should be at least 56 dp high where practical.
- Secondary controls must be at least 48 dp.
- Space destructive or competing actions away from the primary payment action.

### 8. UPI needs exact transaction identity and independent verification

NPCI identifies merchant identity, transaction reference, and amount as critical dynamic-QR fields. Google’s India integration guidance requires a unique transaction ID and warns that even a submitted or succeeded app response must be verified with the PSP or payment aggregator to prevent fraud.

Sources:

- [NPCI: Merchant UPI QR requirements](https://www.npci.org.in/PDF/npci/upi/circular/2017/Circular18_BankCompliances_to_enbaleUPIMerchantecosystem_0.pdf)
- [Google Pay India: In-app payment integration](https://developers.google.com/pay/india/api/android/in-app-payments)
- [NPCI: UPI FAQ](https://www.npci.org.in/what-we-do/upi/faqs)

Implication:

- The QR binds the exact amount and a unique bill/payment reference.
- The screen prominently displays amount, merchant, reference, and `Waiting for payment`.
- Displaying the QR never closes the bill.
- Manual confirmation is acceptable only as an explicitly labeled MVP compromise.
- Provider verification should replace manual confirmation before the product claims automatic payment verification.

### 9. Payment methods should be stable and configurable

Square and Shopify allow merchants to enable, disable, and reorder payment methods; Lightspeed supports a configured default method.

Sources:

- [Square: Customize payment types](https://squareup.com/help/us/en/article/6389-manage-payment-types-with-the-square-app)
- [Shopify: Manage POS payment methods](https://help.shopify.com/en/manual/sell-in-person/getting-started/setup-payment-method/enable-payments)
- [Lightspeed: POS payment configuration](https://k-series-support.lightspeedhq.com/hc/en-us/articles/1260804606610-Managing-and-understanding-POS-configurations)

Implication:

- MVP order remains stable: Cash, UPI, Credit.
- Do not dynamically reorder methods based on recent use; moving targets increase selection risk.
- Later, the owner may configure enabled methods and one default method per store.

## Recommended interaction flow

```text
Active bill
  |
  | Pay ₹1,240
  v
Payment selection
  |-- Cash --> exact prefilled / suggested tender / manual tender
  |              |
  |              v
  |          record payment --> Change due --> next bill or receipt
  |
  |-- UPI ---> exact dynamic QR --> waiting
  |              |
  |              v
  |          verified or manual confirmation --> paid --> next bill or receipt
  |
  `-- Credit -> phone lookup -> customer name -> optional due date/note
                 |
                 v
             save outstanding credit --> credit recorded --> next bill
```

## Recommended screen architecture

### Active bill

- Primary action: `Pay ₹1,240`, not `Complete bill`.
- Keep the total adjacent to the action.
- Do not display customer or payment fields here.

### Payment selection sheet

- Large total at top.
- Three large labeled method buttons: Cash, UPI, Credit.
- Tapping a method advances immediately; remove the extra `Continue with Cash` step.
- Keep `Back to bill` available through the standard sheet dismissal and Android back behavior rather than a second large button.

### Cash state

- Total remains visible.
- `Cash received` is prefilled with the exact total.
- Suggested tender values are computed from the next useful Indian notes or round amounts.
- Manual numeric entry uses a stable numeric keyboard.
- Change updates live.
- One primary action: `Accept ₹1,240 cash`.

### Cash result

- Primary content is `Return ₹260` or `Exact cash received`.
- Keep it visible until acknowledged.
- Primary action: `Done — next bill`.
- Secondary actions: `Add customer / receipt`, `Other bills`, and `View sale`.

### UPI state

- Large QR, exact total, merchant name, and transaction reference.
- Explicit `Waiting for payment` state.
- Manual MVP action: `I have received ₹1,240`.
- This wording is clearer about what the cashier is attesting than `Confirm payment received`.
- A provider-integrated version replaces the manual button with automatic status and a guarded fallback.

### Credit state

- Heading uses `Credit (Udhaar)` to reduce ambiguity.
- Phone number appears first because it finds an existing customer.
- Name follows and is filled when a match exists.
- Due date and note remain optional and collapsed until requested.
- Primary action: `Save ₹1,240 as credit`.
- Confirmation: `₹1,240 outstanding for Ramesh Kumar`; never show a paid checkmark.

## Visual-system recommendation

Use the approved light Material direction, but simplify it:

- Warm neutral background and dark text.
- One restrained store accent color.
- No cultural texture, rotated labels, oversized editorial type, or decorative numbering in the transactional flow.
- Reserve green for confirmed paid success, amber for pending/outstanding, and red for destructive/error states.
- Use one container for the active task, not multiple nested cards.
- Use tabular numerals for totals, tendered cash, and change.
- Keep primary actions in the lower thumb region with safe-area padding.
- Maintain the same title, total position, and action position across payment states to reduce relearning.

## Why the rejected concept failed

The rejected ledger concept violated several evidence-backed requirements:

- visual identity competed with the total and payment task;
- rotated labels and decorative numbering increased interpretation cost;
- the expanded accordion combined selection and Cash entry before the cashier had intentionally chosen a method;
- dense borders and textured surfaces weakened field and button affordances;
- uppercase display typography reduced scanability;
- too many competing visual anchors made the next action less obvious; and
- the result looked less like a familiar Android transaction flow.

The lesson is not that the product must be visually generic. Identity should live in color, typography refinement, motion, and small details around the task—not in changing the basic mechanics of a repeated financial operation.

## Validation plan

Research-backed design is a hypothesis until tested with actual users. Run a moderated test with at least five small-shop owners or cashiers using an Android prototype.

### Test tasks

1. Complete an exact Cash sale.
2. Complete a Cash sale requiring change.
3. Display a UPI QR and explain when the sale becomes paid.
4. Record Credit for an existing customer.
5. Record Credit for a new customer.
6. Recover from insufficient stock.
7. Return to another active bill after checkout.

### Measures

- task completion without help;
- time from tapping `Pay` to successful completion;
- wrong-method taps;
- incorrect Cash tender or change;
- attempts to treat a displayed UPI QR as confirmed payment;
- failures to distinguish Credit from paid;
- backtracking and accidental dismissal;
- post-task confidence on a 1–5 scale; and
- System Usability Scale after all tasks.

### Acceptance targets for the prototype

- At least 90% unassisted task completion across all core tasks.
- Median exact-Cash completion in no more than three intentional taps after opening checkout.
- No incorrect change calculation in tested Cash tasks.
- Every participant correctly explains that UPI is unpaid while `Waiting for payment` is visible.
- Every participant identifies Credit as outstanding, not paid.
- No critical action uses a touch target below 48 dp.
- No participant loses or completes the wrong active bill.

If targets are missed, revise the interaction that caused the failure and run one bounded second test round. Do not continue polishing indefinitely without new evidence.
