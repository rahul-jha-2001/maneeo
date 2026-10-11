# System design for products sold loose and in fixed packs

## How established inventory systems model units, packaging, purchasing, and pricing

### Takeaway
Established ERP systems keep one canonical stock unit for an item, convert purchase and sale quantities into that unit, and treat a fixed pack as a product-specific packaging/UOM with a known conversion. They also separate buying prices from selling prices and allow deliberate prices per sale UOM instead of assuming every pack price is a linear multiplication.

### Cited Findings
- ERPNext can sell the same item in different UOMs while maintaining stock in one Stock UOM; a carton of 10 with quantity 3 becomes 30 units in the stock ledger. It supports either UOM-specific prices or conversion-derived prices. — [ERPNext: Selling in Different UOM](https://docs.frappe.io/erpnext/Selling-in-different-UOM)
- ERPNext purchase documents distinguish the Purchase UOM from the Stock UOM, apply a conversion factor, and post the resulting quantity to the stock ledger in the default Stock UOM. — [ERPNext: Purchasing in Different UOM](https://docs.frappe.io/erpnext/user/manual/en/purchasing-in-different-unit)
- ERPNext Item Price records can distinguish buying and selling price lists, bind a rate to a UOM, and represent separate prices for rice sold as 1 kg versus 500 g. — [ERPNext: Item Price](https://docs.frappe.io/erpnext/item-price)
- Odoo defines an inventory UOM, separate purchase units, and product-specific sales packagings. A packaging records a name, contained quantity, reference unit, and optional barcode. — [Odoo 19: Packaging](https://www.odoo.com/documentation/19.0/applications/inventory_and_mrp/inventory/product_management/configure/packaging.html); [Odoo 20: Units of measure](https://www.odoo.com/documentation/20.0/applications/inventory_and_mrp/inventory/product_management/configure/uom.html)
- Odoo distinguishes a product-specific *packaging* such as a six-pack from a physical *package* used for logistics. Scanning a packaging barcode can add its contained quantity to the internal product count. — [Odoo 14: Units of measure, packages, and packagings](https://www.odoo.com/documentation/14.0/applications/inventory_and_mrp/inventory/management/products/usage.html)
- Odoo explicitly notes a limitation of its pooled model: it records total units rather than how many packaging instances remain, and a packaging barcode identifies a packaging type rather than an individual physical package. — [Odoo 19: Configure product](https://www.odoo.com/documentation/19.0/applications/inventory_and_mrp/inventory/product_management/configure.html)

### Inferences
- The project should follow the established “one item, one Stock UOM, many transaction UOMs/packagings” pattern. This is not a special Indian data-model problem.
- Purchase form, sale form, and stock storage are separate concerns. A shop can receive one 25 kg sack at a supplier price, hold 25,000 g, and sell either a 25 kg sack or an arbitrary measured quantity without creating different stock products.
- Pack prices should be independent records. A pack of 12 cigarettes may be discounted relative to 12 singles; deriving every fixed-pack price from the loose price would be incorrect.
- “Package” should be reserved for future physical-container tracking. In the MVP, “selling option” or “pack size” is the clearer domain object.

### Gaps
- The cited platforms expose richer accounting, warehouse, and price-list capabilities than this MVP needs. Their documentation does not prescribe the smallest mobile-shop UX or schema.

## What data model should support rice, oil, and cigarettes

### Takeaway
Use a product-level stock dimension and indivisible base unit, then attach fixed-pack and measured-sale definitions to that product. Keep quantities and money exact, snapshot commercial values on transactions, and prohibit reinterpretation of historical ledger entries.

### Cited Findings
- ERPNext UOMs can be marked “Must be Whole Number,” while conversion factors are stored separately. — [ERPNext: Unit of Measure](https://docs.frappe.io/erpnext/uom)
- ERPNext recommends confirming whether fractional transaction quantities are allowed and warns that changing a conversion factor changes how transaction quantities translate into stock quantities. Its submitted stock and sales quantities should not be reinterpreted. — [ERPNext: Selling in Different UOM](https://docs.frappe.io/erpnext/Selling-in-different-UOM)
- PostgreSQL `numeric`/`decimal` is an exact numeric type, while floating-point values are inexact; PostgreSQL recommends `numeric` where exact storage and calculation matter, including monetary amounts. — [PostgreSQL 18: Data types](https://www.postgresql.org/docs/18/datatype.html); [PostgreSQL 18 documentation PDF](https://www.postgresql.org/files/documentation/pdf/18/postgresql-18-US.pdf)
- GS1 defines a variable-measure trade item as one priced, ordered, or invoiced in a quantity that can vary; for retail POS, either price or quantity must be encoded in the barcode for that individual item. — [GS1: What is a Variable Measure Trade Item?](https://support.gs1.org/support/solutions/articles/43000734396-what-is-a-variable-measure-trade-item-)
- GS1’s 2D retail guidance includes application identifiers for item count and net weight in kilograms. — [GS1: 2D Barcodes at Retail POS Implementation Guideline](https://ref.gs1.org/guidelines/2d-in-retail/1.0.0/GS1-2DRetailPOS-Guideline-i1.0-r-2024-05-28)

### Inferences
- Recommended `product` fields:
  - `stock_dimension`: `count | mass | volume`.
  - `base_unit`: `item | gram | millilitre` for the MVP.
  - `base_unit` becomes immutable after the first stock-ledger entry.
  - Optional cached on-hand balance may exist, but the append-only ledger is authoritative.
- Recommended `selling_option` concepts:
  - A **measured option** supplies a price basis, for example ₹60 per 1,000 g or ₹120 per 1,000 ml. At checkout the cashier enters the actual base-unit quantity sold.
  - A **fixed option** supplies an exact conversion and explicit price, for example 25 kg sack = 25,000 g, 15 L tin = 15,000 ml, or cigarette pack = 12 items.
  - Fields should include stable ID, product ID, display name, kind (`measured` or `fixed`), base quantity or pricing-basis quantity, price in paise, optional barcode, active flag, and version.
  - Do not use array position as identity and do not hard-delete an option referenced by transactions; deactivate it for new bills.
- Recommended product examples:

  | Product | Base unit | Measured sale | Fixed sale |
  |---|---:|---|---|
  | Rice | gram | ₹60 per 1,000 g; cashier may enter 250 g, 1.5 kg, etc. | 25 kg sack = 25,000 g at its own price |
  | Oil | millilitre | ₹140 per 1,000 ml; cashier may enter 250 ml, 1 L, etc. | 15 L container = 15,000 ml at its own price |
  | Cigarettes | item/stick | one stick at its own price; count must be integral | pack = 12 sticks at its own price |

- A pack should be a selling option/packaging record—not a variant or separate product—when it consumes the same stock pool at a fixed conversion and has no independent tax, identity, or stock policy. Use a separate product/variant only when it is genuinely stocked independently, cannot be broken into the pooled item, has different tax/composition, or must remain distinguishable throughout inventory.
- A receipt should record `purchase_quantity`, `purchase_uom`, `conversion_to_base`, total cost in paise, and resulting base quantity. It should append the base-unit delta to the ledger. Purchase price should not be forced into the product’s regular selling basis.
- A bill line should snapshot product/option name, conversion or price basis, entered transaction quantity, resulting base quantity, unit price, rounding rule, and final line amount. Later option-price edits must never change old bills.
- Measured-sale arithmetic should use integers/rational arithmetic or Python `Decimal`, never binary floating point. Choose an explicit smallest inventory quantum (1 g, 1 ml, 1 stick for the MVP). Calculate a line amount as `price_paise × sold_base_qty ÷ price_basis_base_qty`, then apply one documented rounding rule at the line boundary. Do not repeatedly round intermediate conversions.
- Validate conversion factors as positive and dimension-compatible: count↔count, mass↔mass, volume↔volume. Cross-dimension conversion such as kilograms to litres requires product-specific density and is deliberately out of scope.

### Gaps
- Neither GS1 nor the ERP documentation selects a universal checkout rounding rule. The product must choose and document one after checking Indian billing/tax requirements.
- A 1 g/1 ml quantum may be insufficient for some commodities or calibrated scales. Supporting milligrams/microlitres or decimal base quantities can be added later if real shop feedback requires it.

## How barcodes, transactions, returns, concurrency, and physical packs should work

### Takeaway
Barcodes identify either the base product or a specific packaging/sale option; every stock-changing action converts to the immutable base unit and appends an auditable ledger entry inside one ACID transaction. A pooled MVP intentionally cannot distinguish unopened packages from equivalent loose stock.

### Cited Findings
- Odoo supports barcodes on both product variants and product packagings; a packaging record carries its contained quantity and can be restricted to sales or purchasing. — [Odoo 18: Product and location barcodes](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/barcode/setup/software.html)
- GS1 guidance states that different multipacks/quantities of the same trade item require distinct GTINs, supporting package-specific barcode identity. — [GS1 General Specifications 19.0](https://ref.gs1.org/standards/genspecs/19.0.0/); [GS1 Product and Version Implementation Guide](https://www.gs1.org/docs/barcodes/BD_Implementation_Guide_v1_0_24_aug_2010.pdf)
- Odoo reports that a packaging barcode represents a packaging type, not a uniquely tracked physical package, and pooled inventory records units rather than counts of remaining packagings. — [Odoo 19: Configure product](https://www.odoo.com/documentation/19.0/applications/inventory_and_mrp/inventory/product_management/configure.html)
- ERPNext recommends creating a return from the original transaction so original items and rates are carried forward; returned stock is posted as an inverse movement, while accounting credit can be kept separate when appropriate. — [ERPNext: Sales Return](https://docs.frappe.io/erpnext/sales-return)
- Odoo likewise values a customer return created from the original delivery at the cost at which the goods left, reversing the original move rather than valuing it at today’s cost. — [Odoo 19: Valuation of stock movements](https://www.odoo.com/documentation/19.0/applications/inventory_and_mrp/inventory/inventory_valuation/operations_valuation.html)
- Odoo reverses an inventory adjustment by adding a new reversal line rather than deleting the original move, preserving history. — [Odoo 19: Inventory adjustments](https://www.odoo.com/documentation/19.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management/count_products.html)
- PostgreSQL row locks acquired with `SELECT ... FOR UPDATE` block conflicting writers until the transaction ends; at Repeatable Read or Serializable isolation, PostgreSQL raises an error if the row changed after the transaction began. — [PostgreSQL 18: Explicit locking](https://www.postgresql.org/docs/18/explicit-locking.html)

### Inferences
- Barcode resolution should return `(product_id, selling_option_id?)`, not only a product. A manufacturer barcode on a 12-stick pack should choose that pack and decrement 12 sticks. A product/internal barcode can open the product’s available sale modes. Enforce uniqueness for active barcode values within a store; retain an audit/history strategy when reassigning them.
- A true scale barcode containing weight/price is a later integration. The MVP can scan product/pack barcodes and ask for quantity for measured options. Do not pretend an ordinary product GTIN encodes the weighed amount.
- Checkout transaction invariant:
  1. Claim the request’s idempotency key.
  2. Lock every affected product/balance row in deterministic order.
  3. Resolve each bill line to an exact base quantity using the snapshotted option conversion.
  4. Reject non-positive quantities and insufficient stock; do not allow negative stock.
  5. Append sale ledger entries, update the cached balance if used, persist immutable bill-line snapshots, and settle the bill in the same database transaction.
  6. Commit once; uncertain clients retry with the same idempotency key.
- Use optimistic versions/`If-Match` for user edits to products and options, and database row locks for stock checkout. These solve different races: stale editing versus concurrent decrements.
- Returns should reference the original bill line and append the exact inverse base quantity for the amount actually returned. Use the original conversion and commercial snapshot; never resolve a return using today’s option definition or price. Cap cumulative returns at the original sold base quantity.
- Stock adjustments should append reasoned delta entries, never edit/delete the old ledger. `on_hand = Σ ledger.delta_base_qty`; if a balance column is maintained for speed, update it atomically with the ledger append and periodically reconcile it.
- **Deliberate MVP limitation:** one pooled balance cannot tell whether 25,000 g of rice is one sealed 25 kg sack, portions from opened sacks, or loose rice. Therefore a whole-sack button can only check total grams, not the existence of an unopened sack. The UI should not promise sealed-pack availability.
- A future sealed/open model would add stock buckets or package instances and an explicit “open pack” conversion: decrement one sealed 25 kg package and increase 25,000 g of loose stock without changing total product quantity/value. This adds operational steps, reconciliation, returns complexity, and package identity; it should wait for demonstrated shop need.
- The MVP should also defer lots/batches and expiry, serial numbers, multiple packaging layers/pallets, supplier-specific conversions beyond simple purchase UOMs, density conversions, catch-weight accounting, scale-generated variable barcodes, recipes/manufacturing, and FIFO/average-cost profitability unless required by the first real stores.

### Gaps
- Public ERP documentation confirms pooled-stock behavior but does not quantify how often small retailers need sealed-versus-open tracking. That decision needs field observation with target shopkeepers.
- Barcode ownership and GTIN allocation rules are global, but shops may also use local/internal codes. The exact collision/reuse policy should be finalized with the application’s multi-store tenancy rules.
