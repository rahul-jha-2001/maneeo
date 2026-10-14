# Inventory TODO

## Replace the locked stock-basis control on product edit

**Status:** Pending

### Problem

The product edit form currently shows **How is stock counted?** as a disabled
control. Although the underlying stock basis must remain stable after inventory
history exists, presenting the original selector as locked makes the form feel
arbitrarily restricted and exposes an internal accounting constraint as a UI
limitation.

### Required workflow

- During product creation, ask the user whether stock is tracked by item,
  weight, or volume.
- During product editing, do not show a disabled selector or padlock.
- Replace it with a compact summary, for example:
  - `Stock tracked in: pieces`
  - `10 pieces currently available`
- Keep selling options independently editable and active/inactive.
- Explain their stock effect where useful, for example:
  - `1 piece removes 1 piece from stock`
  - `5 pack removes 5 pieces from stock`
  - `25 kg sack removes 25 kg from stock`

### Accounting invariant

The backend stock basis remains authoritative. It must not be changed casually
after ledger or billing history exists because stock totals, selling-option
conversions, ledger entries, and historical bills depend on that basis.

This TODO changes how that invariant is presented; it does not remove the
invariant or weaken ledger correctness.

### Future correction flow

A deliberate **Correct stock basis** migration may be designed later for genuine
setup mistakes. It must explicitly reconcile current stock, selling options,
and historical data. It is out of scope for this TODO.

## Allow deliberate stock-counting changes

**Status:** Deferred — requires an inventory-accounting design before implementation

The shopkeeper must eventually have a safe way to correct how an existing
product's stock is counted, including changes such as:

- pieces to weight;
- pieces to volume;
- weight to volume, where the user supplies an explicit conversion;
- correcting an incorrectly selected base unit without losing historical data.

This must be a dedicated migration workflow rather than an unlocked dropdown.
The workflow must:

1. show the current stock basis, current balance and affected selling options;
2. require the user to enter or confirm the conversion into the new basis;
3. preview the resulting stock balance before confirmation;
4. create an auditable stock-basis migration or opening-balance adjustment;
5. preserve old ledger entries and completed bill-line snapshots in their
   original units;
6. update live selling options to the new basis or require the user to repair
   incompatible options;
7. block or explicitly resolve open draft bills that still use the old basis;
8. use version checks and idempotency so retrying cannot convert stock twice;
9. explain that the change affects future inventory and sales while historical
   bills remain unchanged.

Before implementation, define versioned inventory-basis records and the exact
rounding policy for conversions that do not produce whole base units. Add
backend migration, concurrency and rollback tests plus Flutter preview,
confirmation and recovery tests.

### Acceptance criteria

- New products still require a stock-basis selection.
- Existing products show a readable stock-basis summary instead of disabled
  selection controls.
- No padlock or generic locked-state treatment is shown for the stock basis.
- Selling-option editing and activation remain available.
- Existing backend base-unit and ledger safety rules remain enforced.
- Widget tests cover both new-product selection and existing-product summary
  states.
