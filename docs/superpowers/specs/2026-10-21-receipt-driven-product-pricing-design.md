# Receipt-Driven Product Pricing Design

## Intent

Product setup should describe what an item is and how it can be sold. Commercial values should be established when stock is actually received, because that is when the shopkeeper knows the purchase cost and intended selling price.

## Product setup

- Creating a product requires its identity, base unit, and at least one selling option.
- Barcode and HSN/SAC code are optional.
- Cost price and selling price are not requested during creation.
- A newly created product has zero stock, a zero/unset cost basis, and zero-valued selling-option prices until its first receipt.
- Editing an existing product may continue to expose explicit price editing for exceptional corrections; this change only removes pricing from the creation flow.

## Receiving stock

- A positive stock receipt requires received quantity, total purchase cost, and selling price.
- Existing pack and custom-quantity entry remain supported.
- For a custom receipt, the shopkeeper can enter `10 pieces` and a total cost of `₹500`; the current cost basis becomes `₹500 / 10 pieces` without rounding it to ₹50 in storage.
- Weight and volume receipts use the converted base quantity, such as `2.5 kg` becoming a cost basis of the entered total divided by `2500 grams`.
- The entered selling price applies to the product's primary active selling option: the active option with the lowest `(sort_order, id)` ordering.
- The product's `default_selling_price_paise` and that primary option's `price_paise` are updated atomically with stock and the ledger entry.
- Secondary selling-option prices are not changed.
- The latest successful positive receipt becomes the current product cost basis and primary selling price.

## History

Every receipt preserves immutable commercial facts:

- total purchase cost;
- received base quantity, already represented by the ledger delta;
- selling-price snapshot;
- selling-price basis in base units;
- the primary selling option to which that price applied.

This supports later batch/lot and expiry modeling without pretending that the whole current stock is already batch-addressable. Corrections, reductions, and sale entries do not update current prices or populate receipt price snapshots.

## Consistency and failure behavior

- Stock, product cost basis, product default selling price, primary-option price, and the ledger receipt are committed in one database transaction.
- An invalid/inactive/missing primary option rejects the receipt without changing stock or prices.
- Replayed idempotency keys return the original result and do not reapply stock or price changes.
- A failed receipt leaves the previous stock and prices untouched.
- Money remains integer paise. Exact cost ratios use `cost_price_paise / cost_basis_base_quantity`; no floating-point arithmetic is introduced.

## API rollout

- Receipt `total_cost_paise` and `selling_price_paise` are intentionally required API fields. Backend and mobile builds containing this contract must be deployed together; older clients receive HTTP 422 and are not silently assigned fabricated prices.
- The catalog create API retains its legacy opening-price/stock fields for imports and administrative integrations. The interactive Flutter creation flow sends zero stock and zero prices; exceptional price corrections remain available through product editing.

## UX

- Product creation no longer shows cost or selling-price inputs.
- The receive-stock screen labels purchase cost as the total for the quantity being received.
- It requires both total purchase cost and primary selling price, shows the primary option/basis receiving the price, and previews the derived per-item/per-weight cost.
- The stock ledger shows both the historical total purchase cost and selling-price snapshot for receipts.

## Non-goals

- Batch, lot, expiry, FIFO/FEFO allocation, and batch-specific billing are deferred.
- A receipt does not recalculate secondary pack prices.
- This does not introduce weighted-average inventory costing; current cost is the latest-receipt basis.

