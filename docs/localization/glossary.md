# Localization glossary (draft)

Status: draft for translator and shopkeeper review. English is the source language; each term lists a decision for translators.

Decision key: **Translate** = use the natural local word. **Keep** = keep the English word in Latin script. **Transliterate** = write the English word in the local script, as shopkeepers say it.

| Term (English UI) | Meaning | Decision (proposed) |
|---|---|---|
| Bill | A sale record for one customer | Translate; Transliterate "bill" where it is the everyday word |
| Draft | An unfinished bill that can be resumed | Translate |
| Stock | Quantity on hand | Transliterate |
| Pack | A fixed-size way of selling a product (5 kg bag) | Translate |
| Loose | Sold by measured quantity (by weight or volume) | Translate |
| Selling option | One way a product is sold | Translate; avoid "option" as a UI-only word |
| Inactive | Hidden from Inventory and Billing, history kept | Translate; same word everywhere |
| Stop carrying | Entry point to make a product inactive or delete it | Translate as an action |
| Delete permanently | Irreversible removal | Translate; must read as irreversible |
| Credit | Sale paid later, recorded against a customer | Translate ("udhaar" style local word) after review |
| UPI | Payment method | Keep |
| Owner / Cashier / Inventory worker | Store roles | Translate |
| Staff | People with access to a store | Translate |
| Access request | A request to join a store | Translate |
| Suspend / Reactivate | Block or restore a staff member | Translate |
| Barcode | Product code | Transliterate |
| Scan | Read a barcode with the camera | Translate |
| Low-stock alert | Warning when stock falls below a set level | Translate |

## Style rules for source strings

1. One concept, one word. Do not alternate "Stop carrying", "Stopped selling" and "inactive" for the same state without a reason.
2. Write complete sentences with named placeholders, never fragments joined in code.
3. Use sentence case for titles and buttons.
4. Mark optional fields with "(optional)"; do not use `*`.
5. Put instructions in helper text that stays visible, not in hint text that disappears when the user types.
6. Error messages say what failed and what to do next. They never show exception text.
