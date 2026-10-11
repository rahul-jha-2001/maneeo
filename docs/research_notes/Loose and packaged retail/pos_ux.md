# Mobile POS UX for loose and packaged goods

## How do established POS and inventory systems model units, packs, prices, and barcodes?

### Takeaway
Mature systems do not treat a sack, carton, or packet as a separate stock pool by default. They keep inventory in one stock unit, define alternate transaction or packaging units with conversion factors, and may give each unit or package its own price and barcode.

### Cited Findings
- ERPNext explicitly supports selling the same item in multiple units while maintaining inventory in one Stock UOM. Each alternate UOM has a conversion factor; a transaction shows both the chosen transaction quantity and converted stock quantity. For example, three cartons at ten units per carton become 30 stock units. — [ERPNext: Selling in Different UOM](https://docs.frappe.io/erpnext/Selling-in-different-UOM)
- ERPNext distinguishes deliberately priced alternate units from mechanically converted prices: sellers can create a separate Item Price for each UOM, or enable conversion-derived pricing when the alternate price should be proportional. — [ERPNext: Selling in Different UOM](https://docs.frappe.io/erpnext/Selling-in-different-UOM)
- ERPNext says an Item Price is always attached to a UOM and uses rice sold as 1 kg and 500 g packets as its example; its `Packing Unit` specifies how many units must be bought or sold in that UOM. — [ERPNext: Item Price](https://docs.frappe.io/erpnext/item-price)
- ERPNext separates the default sales UOM from the stock UOM and supports alternate UOMs. Its item documentation also distinguishes `Weight Per Unit`, using examples such as “1 kilo of biscuits or 10 biscuits per pack.” — [ERPNext: Item](https://docs.frappe.io/erpnext/item)
- Odoo describes a stock/sales UOM and a supplier purchase UOM, automatically converting between them when they are in the same measurement category. It also explicitly cites buying a big pack and selling individual units as a UOM-conversion case. — [Odoo: Units of measure](https://www.odoo.com/documentation/20.0/applications/inventory_and_mrp/inventory/product_management/configure/uom.html)
- Odoo treats product packaging as product-specific and allows a packaging name, contained quantity, and barcode. Its example defines a six-pack containing six units; scanning a packaging barcode during inventory work adds the contained unit count. — [Odoo: Units of measure, packages, and packagings](https://www.odoo.com/documentation/14.0/applications/inventory_and_mrp/inventory/management/products/usage.html)
- Square supports “per item,” grams, kilograms, millilitres, custom units, and configurable decimal precision up to five decimal places. A selected unit also has a unit cost. — [Square: Create and edit item unit types](https://squareup.com/help/au/en/article/6678-item-unit-type-and-decimal-quantities-faqs)
- Square for Retail distinguishes `Stockable` and `Sellable`, explicitly allowing inventory to be tracked using a unit different from the unit used for sale. It also offers a setting that determines whether adding an item should immediately add it or prompt for modifiers/variations. — [Square: Bulk import items](https://squareup.com/help/au/en/article/5153-import-items-online)
- Shopify primarily manages stock per product variant rather than through a general conversion model. It permits multiple barcodes per product or variant, and scanning outside search matches directly to the variant; if a code is shared, POS asks the operator to choose a product. — [Shopify: Product details page](https://help.shopify.com/en/manual/products/details/product-details-page); [Shopify: Searching for products in POS](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/inventory-management/searching-for-products)
- The 2026 GS1 General Specifications define variable-measure items globally, not as an India-specific category. The varying characteristic may be weight, dimension, number of contained items, or volume, and complete identification combines product identity with variable data. — [GS1 General Specifications, Release 26.0](https://ref.gs1.org/standards/genspecs/)
- GS1 says variable-measure goods appear beyond fresh food, including construction/DIY and hobby goods. Supported data can include count, net weight, and volume. — [GS1: 2D barcodes at retail POS](https://ref.gs1.org/guidelines/2d-in-retail/)

### Inferences
- The most appropriate domain model for this app is `Product -> Stock basis -> Selling options`, not independent inventory variants. `SellingOption` needs a conversion quantity into the product’s immutable stock basis and may have its own price, display name, and barcode.
- Use stock bases of `each`, `gram`, and `millilitre` internally. Display larger units such as kg and litre as reversible input/display conversions, not as separate inventory pools.
- A rice sack, oil container, or cigarette packet is a fixed selling/package option. A custom loose amount is another transaction representation against the same stock pool.
- A “variant” should be reserved for a genuinely different trade item with its own stock identity, such as different brands, flavours, or pack compositions. It should not be the default representation for “sell 1 cigarette or a packet of 12” when both draw from the same inventory.
- Purchase units, stock units, and sales units should be modeled separately even if the first MVP exposes only part of that distinction. This prevents supplier-pack entry from being confused with customer-facing prices.

### Gaps
- Shopify’s official documentation does not present a native shared-stock conversion model comparable to ERPNext or Odoo; its variant model should therefore not be copied for this use case.
- Public Lightspeed documentation located during this research did not provide sufficiently clear, current primary-source detail about shared inventory across packages, so no Lightspeed behavior is relied on here.

## What product-onboarding UX reduces configuration errors on a phone?

### Takeaway
The setup flow should establish the invariant stock basis first, then a common selling mode, and disclose package options only when requested. Every entered conversion should immediately be restated in shopkeeper language before Save.

### Cited Findings
- Nielsen Norman Group recommends progressive disclosure: show the most important options first and expose specialized features only on request. It reports benefits to learnability, efficiency, and error rate, and warns that designs deeper than two disclosure levels commonly lose users. — [NN/g: Progressive Disclosure](https://www.nngroup.com/articles/progressive-disclosure/)
- NN/g’s current form guidance recommends structure, transparency, clarity, and support, notes that single-column layouts outperform multicolumn form layouts, and recommends showing only fields relevant to the current task. — [NN/g: Four principles to reduce cognitive load in forms](https://www.nngroup.com/articles/4-principles-reduce-cognitive-load/)
- Recognition is easier than recall because visible choices supply retrieval cues; contextual tips are preferable to a general tutorial users must remember later. — [NN/g: Recognition and Recall](https://www.nngroup.com/articles/recognition-and-recall/)
- ERPNext warns that changing a conversion factor changes how transaction quantity translates into stock quantity and recommends testing it before use. — [ERPNext: Selling in Different UOM](https://docs.frappe.io/erpnext/Selling-in-different-UOM)
- ERPNext prevents fractional quantities when a UOM is marked “Must be Whole Number,” demonstrating that allowed precision belongs to the measurement unit rather than being a generic product-form setting. — [ERPNext: Unit of Measure](https://docs.frappe.io/erpnext/uom)
- Android recommends matching the soft keyboard to expected input and ensuring the layout adapts to the reduced space when the keyboard is visible. — [Android: Handle keyboard input](https://developer.android.com/develop/ui/views/touch-and-input/keyboard-input)

### Inferences
- Recommended onboarding hierarchy:
  1. `Product name` and optional barcode.
  2. `How do you count this stock?` with three recognizable examples: `Items` (“cigarettes, bottles”), `Weight` (“rice, flour”), `Volume` (“oil, milk”).
  3. `How do you usually sell it?` showing only options valid for that basis.
  4. `Price for [chosen amount]` and optional cost for that same explicitly named amount.
  5. `Opening stock` with its own quantity and friendly unit selector.
  6. Collapsed `Other ways to sell` section for sacks, packs, boxes, containers, or common loose presets.
- Do not initially render an empty selling-option row. Show a concise summary such as `Usually sold loose • ₹60 per 1 kg`, followed by `Add another way to sell`.
- Prefer visible choice cards or chips for the three stock bases rather than a dropdown. Each choice should include one concrete example so operators recognize the business meaning without learning “UOM” terminology.
- For a fixed pack sheet, collect only: option name, contained amount, price, and optional barcode. After every edit, render a plain-language preview such as `1 packet = 12 cigarettes • Selling price ₹220 • Removes 12 cigarettes from stock`.
- For a common loose amount, presets should set the value directly (`100 g`, `250 g`, `500 g`, `1 kg`). Selecting `Custom` should reveal amount and unit fields; showing presets and editable fields simultaneously creates two competing sources of truth.
- Keep opening stock independent of the regular sales amount. Entering `25 kg` should show `Stock added: 25 kg`; it should not ask the user to calculate “25 portions of 1 kg.” Internally the app may store 25,000 g.
- Price and cost labels must carry their basis in the label, not only in helper text: `Selling price for 1 kg` and `Estimated cost for 1 kg`. If cost is normally known by purchase pack, offer a later helper such as `25 kg sack costs ₹1,050 -> ₹42/kg`, but do not silently infer a basis.
- Validate conversions before saving: contained amount must be positive; item-based packs must be whole numbers; weight/volume may use decimals only to the supported precision; derived base quantity must not round to zero; duplicate option names and duplicate barcodes should be rejected.
- Once ledger entries exist, do not reinterpret the product’s stock basis or historical conversion. Present a read-only summary and explain that a new product is required if the physical stock identity genuinely changes.

### Gaps
- The reviewed vendor documentation describes the data model more thoroughly than the exact mobile product-creation interaction. The proposed ordering and wording are evidence-based design recommendations, not copied screens from a single vendor.
- Field testing is still required with Indian shopkeepers to determine whether `Items`, `Pieces`, or a local-language term is best understood for the indivisible stock basis.

## What should happen at billing when scanning a whole pack or selling a loose amount?

### Takeaway
A barcode should express intent whenever possible: a package barcode adds that fixed option immediately, while a normal loose-product barcode opens a focused quantity entry. Weight- or price-encoded barcodes can bypass manual entry when supported.

### Cited Findings
- Odoo’s barcode nomenclature recognizes unit products, packages, weighted products, and price-encoded products as different rule types. Its weighted barcode example identifies the product and 1.5 kg quantity, then creates a 1.5 kg POS line and computes the price. — [Odoo: Barcode nomenclature](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/barcode/operations/barcode_nomenclature.html)
- GS1 defines variable-measure retail workflows globally: loose goods can be weighed at POS, or a store/customer can attach a generated barcode label containing the varying measure or price. — [GS1 General Specifications, variable-measure POS](https://ref.gs1.org/standards/genspecs/23.0.0/)
- GS1 states that a retail variable-measure item’s barcode must include either price or quantity for checkout. — [GS1: What is a Variable Measure Trade Item?](https://support.gs1.org/support/solutions/articles/43000734396-what-is-a-variable-measure-trade-item-)
- Odoo packaging barcodes are associated with a contained quantity, so scanning the packaging identifies the package rather than requiring manual conversion. — [Odoo: Product and packaging barcodes](https://www.odoo.com/documentation/17.0/applications/inventory_and_mrp/barcode/setup/software.html)
- Shopify permits multiple barcodes per product/variant and makes a scan outside search match directly, while ambiguous codes trigger a choice. — [Shopify: Searching for products in POS](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/inventory-management/searching-for-products)
- In Shopify Quick Count, each ordinary barcode scan increments quantity by one, illustrating the expected fast path for fixed-count packages or items. — [Shopify: Changing inventory quantities in POS](https://help.shopify.com/en/manual/sell-in-person/shopify-pos/inventory-management/changing-inventory-quantities-pos)
- Odoo’s scale workflow is: select or scan the weighable product, obtain the weight, compute price, then add it to the order. It blocks confirmation until the scale returns valid state. — [Odoo: Scale in POS](https://www.odoo.com/documentation/master/applications/sales/point_of_sale/hardware_network/scale.html)

### Inferences
- Barcode dispatch rules should be deterministic:
  - Barcode assigned to a fixed option: immediately add one of that option; repeat scans increment it.
  - Barcode assigned only to the loose product: open a quantity sheet with the primary/common quantity preselected.
  - GS1 or retailer variable-measure barcode containing weight/volume/count/price: parse and preview the encoded quantity, then add it without retyping.
  - Unknown barcode: pause scanning and offer `Find product`, `Create product`, and `Try again` without discarding the bill.
  - Ambiguous barcode: never guess; show a short choice sheet and allow the owner to correct the catalog later.
- For a product sold both loose and packed, tapping the product should show the primary fast action first and alternate options underneath. Example: `Rice — 1 kg ₹60` as the main action, then `Custom weight` and `25 kg sack ₹1,350`.
- After a normal loose-product scan, use a one-task bottom sheet: preset quantities, `Custom amount`, calculated price, current stock, and one `Add to bill` button. Preserve scanner pause until the sheet is resolved so repeated camera detections cannot add accidental duplicates.
- Show both customer-facing and stock-facing quantities on the resulting cart line: `1 sack × ₹1,350` with secondary text `25 kg from stock`, or `2.5 kg × ₹60/kg`. This makes conversion errors visible before payment.
- Whole-pack scans should be one-step because the barcode itself identifies the option. Manual selection should require at most two taps for a common preset and three for a custom amount.
- If stock is insufficient, keep the requested option and amount visible, explain `Only 8 kg available`, and offer an inline correction rather than closing the sheet or silently reducing quantity.

### Gaps
- The MVP uses a phone camera rather than an integrated legal-for-trade scale. Manual weight entry should therefore be labeled as operator-entered; regulations around commercial weighing devices require separate jurisdiction-specific review before claiming scale integration.
- Support for GS1 variable-measure/2D data needs a capability audit of the Flutter scanning library before it appears in the implementation plan.

## How should the mobile UI support speed, accessibility, destructive actions, and unreliable connectivity?

### Takeaway
Use a single-column, recognition-led workflow with large targets and contextual summaries. Fast billing must not hide transaction state: uncertain network outcomes need a persistent, retryable state rather than a fresh submission that could duplicate work.

### Cited Findings
- Android recommends touch targets of at least 48 x 48 dp, scalable text in sp, body text no smaller than 12 sp, at least 4.5:1 contrast for ordinary text, and multiple affordances rather than color alone. — [Android: Accessibility design guidance](https://developer.android.com/design/ui/mobile/guides/foundations/accessibility)
- Android 14 supports font scaling to 200% and instructs developers to test at maximum font size, use sp for text and line height, and avoid layout assumptions based on linear scaling. — [Android 14: Nonlinear font scaling](https://developer.android.com/about/versions/14/features#non-linear-font-scaling-to-200)
- Android recommends meaningful descriptions for interactive elements and notes that standard Material components provide much accessibility behavior automatically, while custom controls still need verification. — [Android: Make apps more accessible](https://developer.android.com/guide/topics/ui/accessibility/apps)
- Android’s snackbar guidance positions snackbars as brief, non-blocking feedback for action confirmation, network status, and successful form submission; snackbars can include a single action such as Undo or Retry. — [Android: Snackbar](https://developer.android.com/develop/ui/compose/components/snackbar)
- Material dialogs are intended for urgent information, quick selection, or confirmation and are commonly used for high-risk actions such as deleting progress. — [Android Material: Dialogs](https://developer.android.com/design/building-blocks/dialogs)
- Android warns that mobile connectivity is not reliably long-lived and recommends prioritizing useful information and adapting behavior to connectivity quality. — [Android: Connectivity for billions](https://developer.android.com/docs/quality-guidelines/build-for-billions/connectivity)
- Android’s online-only write guidance says writes crossing a network boundary can fail and the app must communicate failure or disable the write while offline; it suggests an alert dialog or snackbar for offline status. — [Android: Build an offline-first app, writes](https://developer.android.com/topic/architecture/data-layer/offline-first#writes)
- NN/g’s usability heuristics emphasize visibility of system status, matching real-world language, user control, error prevention, recognition over recall, efficient expert use, and recovery-oriented errors. — [NN/g: 10 usability heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/)
- NN/g recommends errors in plain language that explain both the problem and the solution, while avoiding premature error styling and reserving disruptive error treatments for actual errors. — [NN/g: Hostile Patterns in Error Messages](https://www.nngroup.com/articles/hostile-error-messages/)

### Inferences
- Fast paths should be based on observed frequency, not a permanent assumption. Start with one configurable `Usually sold as` option, place it first, and record which options are actually used so the owner can later change the default.
- Avoid tiny text buttons for `Edit`, `Remove`, unit choices, and quantity presets. Each must have a 48 dp interaction area even if the visible chip or icon is smaller.
- At 200% font scaling, the three stock-basis choices should stack vertically, chips should wrap, and bottom-sheet content should scroll above the keyboard. No essential action should rely on a fixed-height row.
- Use numeric keyboards appropriate to the field, but never rely on keyboard type as validation. Permit decimal entry for weight/volume, whole numbers for pieces, and show the unit suffix adjacent to the entered number.
- Disable the Save/Add button only when validation is impossible or while a request is actively being submitted. Explain the reason inline rather than leaving a disabled action unexplained.
- Removing a newly added unsaved option can be immediate. Removing a persisted option should use an Undo snackbar when the change is readily reversible; if removal would affect history or cannot be undone, use a confirmation dialog naming the option and consequence.
- On confirmed success, update the visible product/bill immediately and use haptic/audio feedback sparingly for scan success. On a known validation failure, keep inputs intact and focus the first problem.
- On an uncertain network outcome, do not tell the user “failed” if the server may have completed the action. Show `Checking whether the item was added…`, prevent duplicate taps, retain the same operation identity for Retry, and reconcile from the server before allowing a new submission. This is a design inference from Android’s warning that network-bound writes can fail or become uncertain, combined with the app’s transactional requirements.
- Since this product is online-required rather than offline-first, cached catalog data may keep search and scan recognition fast, but mutations should clearly display `Saving`, `Saved`, `Couldn’t save`, or `Outcome unknown—check again` states. Never present cached stock as freshly verified without indicating refresh state.
- During checkout, use persistent inline/cart feedback for anything that changes the payable total. Reserve transient snackbars for secondary confirmation because they can disappear while the shopkeeper is serving a customer.

### Gaps
- No public vendor source establishes a universal tap-count target for mobile grocery billing. The proposed one-to-three-interaction fast paths require timed field tests with real shopkeepers.
- Accessibility Scanner and automated widget tests cannot establish whether the terminology is understood under queue pressure; moderated usability tests in relevant local languages remain necessary.
