# Enterprise ERP product masters

## What canonical product entities and scoping layers do these ERPs use?

### Takeaway
All four suites separate a durable product/item identity from at least some operational context, but the separation is most explicit in Dynamics 365 (shared product → released product/legal entity), Oracle Fusion (master/definition organization → child/reference or inventory organization), and SAP (client-level general data → plant, storage-location, and sales-area views). NetSuite is more record-centric: the item is the main operational record, with subsidiaries and locations providing organizational scope rather than a distinct global/released-product abstraction in the public documentation reviewed.

### Cited Findings
- SAP S/4HANA stores general product data—material number, description, UOMs, weight, volume—once and identically across sales organizations, plants, and storage locations; it stores sales data for a sales organization/distribution-channel pair and planning data at plant level. — [SAP Help: Data Structure of the Material Master Record](https://help.sap.com/docs/SAP_S4HANA_ON-PREMISE/7b24a64d9d0941bda1afa753263d9e39/078bc95360267214e10000000a174cb4.html)
- SAP's purchasing view describes a hierarchy of client-level general data, plant-specific procurement/planning data, and storage-location stock data; SAP says this avoids redundant storage when the same material exists in multiple plants or stores. — [SAP Help: Material Master Data](https://help.sap.com/docs/SAP_S4HANA_CLOUD_PE/af9ef57f504840d2b81be8667206d485/3d7eb65334e6b54ce10000000a174cb4.html)
- SAP treats a plant as a production, procurement, planning, or retail/wholesale site, and subdivides it into storage locations; plant-level data includes MRP and forecast settings. — [SAP Help: Plant](https://help.sap.com/docs/SAP_S4HANA_ON-PREMISE/f5d3e1005efd4e86acf9a65abf428082/7c971ea4b4734202af125ab70f8f1bc7.html)
- Dynamics 365 uses organization-wide shared product definitions and creates “released products” for specific legal entities, where additional entity-specific properties are completed. — [Microsoft Learn: Product information overview](https://learn.microsoft.com/en-us/dynamics365/supply-chain/pim/product-information)
- Dynamics Commerce requires a product to be released to a legal entity before it can be available in that entity's channels; assortments then determine which released products reach which channels. — [Microsoft Learn: Set up retail products](https://learn.microsoft.com/en-us/dynamics365/commerce/set-up-retail-products)
- Oracle Fusion distinguishes item organizations, which can define/list items without inventory balances or financial transactions, from inventory organizations, which are tied to business units/legal entities and support transactional processes. — [Oracle: Item Organizations](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26b/faipr/item-organizations.html)
- Oracle says an enterprise typically needs only one item master organization; items are created there and assigned to other organizations. It also supports definition organizations and read-only reference organizations whose attributes derive from the definition organization. — [Oracle: Inventory Organization Parameters](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26a/faicf/inventory-organization-parameters.html)
- In an Oracle reference organization, inherited item data including attachments, attributes, category assignments, GTINs, structures, cross-references, and trading-partner items is read-only and comes from the definition organization. — [Oracle: Definition and Reference Organizations](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/25d/faipr/considerations-while-creating-item-definition-organization-and.html)
- NetSuite's public help describes item records as goods/services sold, parts/materials purchased, and transaction line types; availability of item types depends on enabled account features. — [Oracle NetSuite: Usage Notes for Item Record Types](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/section_N3705128.html)
- In NetSuite POS, locations represent stores, outlets, or warehouses and carry subsidiary, currency, tax, and optional location price-level settings. — [Oracle NetSuite: Working with Locations](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/section_4846759449.html)

### Inferences
- A growing retail system should adopt a three-layer model early: `Product`/`Variant` for shared identity and content, `StoreProduct` (or `ChannelListing`) for sellability and store-specific overrides, and `InventoryItemState` for stock/tracking configuration. This captures the common enterprise boundary without copying their full organizational machinery.
- Store availability should be an explicit relation with effective dates/status, not inferred from presence of price or stock. That follows Dynamics assortments and Oracle organization assignment while remaining offline-cache-friendly.
- Legal-entity/company scope and physical-store scope should remain separate concepts even if the first deployment has one company and one store.

### Gaps
- Public NetSuite documentation reviewed does not expose a canonical schema comparable to Dynamics shared/released products or Oracle definition/reference organizations; account features, SuiteCloud records, and OneWorld configuration affect the concrete model.
- SAP retail terminology varies by edition and activated components (“material,” “product,” and retail “article”); implementation-level table details were deliberately excluded because the objective is domain architecture, not physical SAP schema replication.

## How do global definitions coexist with legal-entity and store-specific operational data?

### Takeaway
Enterprise systems publish or assign controlled global definitions into progressively narrower scopes, then attach operational data—tax, sales units, replenishment, price, availability, and stock—to those scopes. Store availability is normally a policy/listing concept, not a mutation of the global product.

### Cited Findings
- SAP sales data is keyed by product, sales organization, and distribution channel; fields include supplying plant, sales UOM, minimum order quantity, product hierarchy, and validity-dated sales status. — [SAP Help: Sales Organization Data API](https://help.sap.com/docs/SAP_S4HANA_CLOUD/3c916ef10fc240c9afc594b346ffaf77/4810355824b1a107e10000000a441470.html)
- SAP distribution channels allow the same material to be sold under different conditions, such as wholesale versus retail pricing. — [SAP Help: Organizational Structure of the Material Master](https://help.sap.com/docs/SAP_ERP/a428aae377ba4a1199c3ecc8b7f5f33d/048bc95360267214e10000000a174cb4.html)
- In SAP Retail, each article belongs to one merchandise category; merchandise categories can be assigned to stores/departments, and articles can be automatically listed in stores assigned to the category under a listing procedure. — [SAP Help: Merchandise Category](https://help.sap.com/docs/SAP_ERP_SPV/82265744ff764efb8b48ef431235214c/5632c353b677b44ce10000000a174cb4.html)
- Dynamics defines products globally, releases them to legal entities, and then uses assortments to map products or product-category groups to channels or channel groups, optionally for a specific period. — [Microsoft Learn: Assortment management](https://learn.microsoft.com/en-us/dynamics365/commerce/assortments)
- Dynamics supports separate hierarchy purposes: an overall product hierarchy for merchandising/pricing/reporting, supplemental hierarchies, and a navigation hierarchy for POS/e-commerce browsing; category properties can be inherited by products. — [Microsoft Learn: Commerce hierarchies](https://learn.microsoft.com/en-us/dynamics365/commerce/retail-hierarchies)
- Oracle item organizations can model products listed by retail outlets even when another system owns inventory transactions, while inventory organizations provide transaction-capable operational scope. — [Oracle: Item Organizations](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26b/faipr/item-organizations.html)
- NetSuite POS locations bind stores to subsidiaries and may select a location-specific price level; tax behavior also depends on subsidiary/location configuration. — [Oracle NetSuite: Working with Locations](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/section_4846759449.html)

### Inferences
- Model “sellable here” separately from product existence. A compact `StoreAssortmentEntry(store_id, variant_id, status, valid_from, valid_to, source)` can support store activation, temporary delisting, and deterministic offline snapshots.
- Use inheritance only for authoring; materialize the resolved store-facing record into the mobile catalog. Enterprise hierarchies are powerful centrally but expensive to evaluate repeatedly offline.
- Store overrides should be sparse and typed (price source, local alias, local tax override only where lawful, shelf/bin location), with a clear precedence chain and audit source.

### Gaps
- The exact precedence rules for every SAP/Oracle organizational view are process- and configuration-dependent; public documentation supports the layering but not one universal override algorithm.

## How do they model variants, identifiers, packs, units, pricing, tax, and inventory tracking?

### Takeaway
The repeated pattern is: a distinct sellable variant/SKU; multiple typed identifiers bound to the correct variant and UOM/pack; explicit UOM conversions; contextual, effective-dated pricing outside the product core; and inventory dimensions (site/location/status/lot/serial) outside descriptive product attributes.

### Cited Findings

#### Variants
- Dynamics product masters use combinations of color, configuration, size, style, and version dimensions to identify variants; physical dimensions belong to the master and are shared by variants. — [Microsoft Learn: Product dimensions](https://learn.microsoft.com/en-us/dynamics365/supply-chain/pim/product-dimensions)
- SAP Retail stock reporting distinguishes a generic article from its assigned variants and can display stock split by variant at an organizational level. — [SAP Help: Inventory Management Stock Overview](https://help.sap.com/docs/SAP_S4HANA_CLOUD/64609d0ecac54654b0837cba34555b82/bc17c353b677b44ce10000000a174cb4.html)
- Oracle uses style items to group SKUs differentiated by variant attributes such as color, size, flavor, or package size; rules can derive SKU descriptions from the style plus variant attributes. — [Oracle: Item Rule Expressions with Business Entities](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/25d/faipr/item-rule-expressions-with-business-entities.html)
- NetSuite matrix items consist of a parent and independently tracked child items for each option combination; only children transact, and the matrix supports up to 2,000 option combinations. — [Oracle NetSuite: Matrix Items](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/section_N2227654.html)

#### Identifiers, UOMs, and packs
- Dynamics distinguishes product number, item number, customer/vendor identifiers, external codes, GTINs, and barcodes. It permits multiple GTINs per product and UOM because GTIN commonly identifies a packaging unit; GTIN uniqueness is enforced within a legal entity. — [Microsoft Learn: Product identifiers](https://learn.microsoft.com/en-us/dynamics365/supply-chain/pim/product-identifiers)
- Dynamics supports product-specific intra-class UOM conversions and warehouse unit sequences such as each, box, and pallet, with the smallest unit recommended as the inventory unit. — [Microsoft Learn: Manage units of measure](https://learn.microsoft.com/en-us/dynamics365/supply-chain/pim/tasks/manage-unit-measure); [Microsoft Learn: Exchange data between systems](https://learn.microsoft.com/en-us/dynamics365/supply-chain/warehousing/wms-only-mode-exchange-data)
- Oracle packaging hierarchies model a base item and any number of pack levels (for example each → inner pack → case), allow a base item in multiple pack hierarchies, and associate pack levels with Trade Item Unit Descriptors and GTIN-bearing pack items. — [Oracle: Manage the Packaging Hierarchy](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26a/fapim/manage-the-packaging-hierarchy.html)
- Oracle only permits packaging-hierarchy creation/update in the master organization, after which the hierarchy is assigned to child organizations. — [Oracle: Manage the Packaging Hierarchy](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26a/fapim/manage-the-packaging-hierarchy.html)
- NetSuite offers a single UPC Code field on the item record in the documented standard UI; when blank, labels use item name/number in Code 128, while populated values print UPC and NetSuite supports UPC-A/EAN labels. — [Oracle NetSuite: Using Code 128 Bar Codes](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/article_163292085605.html)

#### Pricing and tax
- Dynamics separates base price on the released product from sales-price trade agreements and Commerce price adjustments. Trade agreements have customer scopes; price groups attach price/discount policy to channels, catalogs, affiliations, and loyalty programs. — [Microsoft Learn: Retail sales price management](https://learn.microsoft.com/en-us/dynamics365/commerce/price-management)
- Dynamics price computation considers UOM, price quantity, and currency and generally selects the lowest applicable price and discount combination, subject to configured concurrency behavior. — [Microsoft Learn: Retail sales price management](https://learn.microsoft.com/en-us/dynamics365/commerce/price-management)
- Oracle Pricing models separate charge definitions for price, fee, freight, service, handling, insurance, and returns and includes a tax charge type; price rules reference these definitions. — [Oracle: Manage Pricing Charge Definitions](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/25d/faupr/manage-pricing-charge-definitions.html)
- NetSuite supports customer price levels, pricing groups, and item-specific customer prices, with item-specific pricing overriding group/customer price levels. — [Oracle NetSuite: Setting Up Price Levels for Customers](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/section_N2182485.html)
- NetSuite SuiteTax can keep both tax-inclusive and tax-exclusive item prices and choose between them at transaction time; price levels, quantity schedules, discounts, shipping, and handling follow the chosen tax mode. — [Oracle NetSuite: Tax Inclusive Pricing in SuiteTax](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/article_0911124329.html)

#### Inventory dimensions, lots, and serials
- Dynamics separates product dimensions from storage dimensions (site, warehouse, location, license plate) and tracking dimensions (owner, batch, serial); these dimensions appear on inventory transactions and can be used for tracing. — [Microsoft Learn: Exchange data between systems](https://learn.microsoft.com/en-us/dynamics365/supply-chain/warehousing/wms-only-mode-exchange-data); [Microsoft Learn: Inventory transaction details](https://learn.microsoft.com/en-us/dynamics365/supply-chain/inventory/inventory-transactions-details)
- Dynamics trace supports forward/backward lineage from purchasing through production and sales using item, variant, storage, batch, vendor-batch, or serial criteria. — [Microsoft Learn: Item and raw material tracing](https://learn.microsoft.com/en-us/dynamics365/supply-chain/inventory/trace-items-raw-materials-inventory-production-sales)
- Oracle item inventory attributes independently enable stocking/transacting, lot control, lot expiration/maturity/hold/status, serial-generation timing, serial status, and locator/subinventory restrictions. — [Oracle: Item Inventory Attributes](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26d/fapim/item-inventory-attributes.html)
- NetSuite models matrix variations independently from lot/serial tracking; custom item-number fields can attach quality-control or recall information to specific lot or serial records. — [Oracle NetSuite: Creating Custom Item Number Fields](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/section_N2829121.html)

### Inferences
- Barcode lookup should resolve to `(variant_id, packaging_uom_id)`, not only `product_id`. A barcode for a case must yield both the SKU and conversion quantity; this prevents case scans from silently selling one each.
- Store all identifiers in a many-to-one typed table with normalized scan value, issuer/type, validity, UOM/pack binding, status, and provenance. Do not add more barcode columns to `products`.
- Keep `Product`, `Variant`, `Pack/UOM`, `PriceRule`, `TaxProfile`, and `InventoryTrackingPolicy` as separate aggregates or modules. ERP evidence consistently shows these lifecycles and scopes diverge.
- A mobile offline catalog should contain precomputed active price/tax/listing projections while preserving rule IDs and timestamps for audit; do not ship a full enterprise pricing engine to the device initially.
- Lot and serial records are inventory instances, not variants. A “500 ml / red” SKU is a variant; batch `B123` and serial `S456` are trace dimensions on stock of that SKU.

### Gaps
- Public SAP material reviewed establishes organizational layering and retail generic-article/variant behavior but did not expose one concise current page covering every GTIN/UOM/pack relationship; SAP implementations also vary by Retail/Fashion activation.
- NetSuite's standard public barcode page documents one UPC field, but SuiteApps/custom records may support richer aliasing; those proprietary/account-specific extensions were not treated as canonical.
- Vendor pricing and tax engines are deeply configurable. Their documented concepts support separation of concerns, but duplicating their precedence algorithms would require product-specific implementation guides and is not warranted for the target system.

## Which enterprise patterns are valuable now, and which should be deferred?

### Takeaway
Adopt the structural invariants that prevent data ambiguity and support offline operation now; defer generalized rule engines, deep organizational hierarchies, and PLM governance until real business requirements justify their operational cost.

### Cited Findings
- Dynamics makes identifiers a multi-type domain and supplies a consolidated identifier entity for import/export, covering item/search names, vendor/customer numbers, external codes, GTINs, and barcodes. — [Microsoft Learn: Product identifiers](https://learn.microsoft.com/en-us/dynamics365/supply-chain/pim/product-identifiers)
- Dynamics assortments explicitly map product/category sets to channel sets and support periods, demonstrating that channel availability is independent from product identity. — [Microsoft Learn: Assortment management](https://learn.microsoft.com/en-us/dynamics365/commerce/assortments)
- Oracle requires every item to have a lifecycle phase and supports progression through design, preproduction/prototype, production, and obsolete phase types. — [Oracle: Item Lifecycle Phases](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/25c/faipr/item-lifecycle-phases.html)
- Oracle Product Hub supports change orders, new-item requests, validation/assignment rules, source/spoke systems, imports, and optional audit history, showing the governance surface area of a mature PIM. — [Oracle: Roadmap for Setting up Product Hub](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26b/faipr/roadmap-for-setting-up-product-hub.html)
- Oracle item templates are organization- and item-class-specific, inherit down class hierarchies, and may overwrite prior values when applied sequentially—useful power with explicit consistency risks. — [Oracle: Manage Item Templates](https://docs.oracle.com/en/cloud/saas/supply-chain-and-manufacturing/26b/faipr/manage-item-templates.html)
- Dynamics warns that adding the version product dimension can break integrations/extensions that assume a fixed inventory-dimension model, illustrating the migration cost of prematurely generalizing variants. — [Microsoft Learn: Product dimensions](https://learn.microsoft.com/en-us/dynamics365/supply-chain/pim/product-dimensions)

### Inferences
- **Adopt now:** immutable UUID identity; human SKU separate from identity; product/variant split; multi-identifier table; explicit base UOM plus rational conversions; pack/barcode binding; store listing; effective-dated store price; tax category/profile reference; soft lifecycle states; per-item lot/serial policy; provenance and `updated_at`/version for sync.
- **Adopt now for offline:** server-owned catalog revision; compact resolved store projection; tombstones for deletions/delistings; deterministic conflict policy; transactional application of catalog deltas; indexes for normalized barcode, SKU, and search tokens.
- **Add when demanded:** multi-level pack hierarchy beyond each/pack/case; customer/vendor aliases; promotional price rules; category inheritance; batch expiry/recall; serial tracking; multiple legal entities; approval workflow.
- **Defer:** arbitrary product-dimension engines, configurable rule-expression languages, PLM/change-order machinery, unlimited organization inheritance, BOM/configurator models, generalized trade-agreement precedence, and warehouse license-plate/reservation hierarchies.
- The safest incremental schema is relational at the write model and denormalized at the mobile read model. Enterprise products centralize governed truth but distribute operational projections; that maps naturally to server master + versioned offline catalog.

### Gaps
- No public vendor evidence establishes the best performance envelope for this specific app, device class, catalog size, or sync topology. Indexing, projection size, and model-loading choices require measurement against the current codebase and production-like data.
- These sources document current vendor capabilities, not adoption rates or customer satisfaction. The recommendations are architectural inferences, not claims that every ERP customer enables every feature.
