# Demo Shop source fixtures

This directory contains the curated external source layer for Maneeo's Demo Shop.
It is intentionally separate from the synthetic prices, costs, inventory, ledger
entries, and bills that the demo seeding service will generate.

## Product data

`catalog.json` contains 32 products selected for barcode-scanning, billing, and
inventory tests. Names, brands, pack descriptions, categories, and barcodes came
from Open Food Facts or Open Products Facts on 2026-10-27. The source record for
every product is retained in the catalog.

The source databases are made available under the Open Database License 1.0.
Required attribution is recorded in `catalog.json`.

## Product images

`image_manifest.json` records the source URL and attribution for every selected
front-pack image. The `images/` directory contains 27 source-selected images that
were downloaded and visually reviewed. Five catalog products have no fixture image:
two had no published front image and three exposed only an unsuitable back or side
view. The omissions and reasons are explicit in the manifest.

Product images contributed to Open Food Facts and Open Products Facts are made
available under the Creative Commons Attribution-ShareAlike license. Keep the
attribution in `image_manifest.json` with any redistributed or adapted fixture.

`images/SHA256SUMS` pins the exact downloaded bytes. The Demo Shop service must
load only files named in the manifest and must process them through Maneeo's normal
image validation pipeline before storage.

These community-maintained records are test fixtures, not authoritative product or
price information. Do not present the synthetic demo values as current MRP or retail
pricing.
