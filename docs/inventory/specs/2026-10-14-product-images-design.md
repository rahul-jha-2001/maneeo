# Product Images (Visual Recognition, Sub-project A)

**Status:** Proposed design, awaiting review
**Date:** 2026-10-14
**Scope:** Backend storage and API for product photos; Flutter capture in the product form
**Parent roadmap:** Milestone 3, Product Enrichment and Visual Identification
(`docs/plans/2026-10-06-long-term-product-roadmap.md`)
**Related:** [`product-barcode-billing-boundaries.md`](../../architecture/product-barcode-billing-boundaries.md)

## Purpose

Let a shopkeeper attach up to five photos of a product's pack front when adding
or editing a product. These photos are the reference material that later
sub-projects use for visual recognition during billing.

This sub-project only **collects, stores and serves** photos. It does not embed,
index or recognise anything.

## Sequencing

| # | Sub-project | Delivers | Depends on |
|---|---|---|---|
| **A** | **Product images (this spec)** | Capture, upload, storage, delete | none |
| B | Embedding index | Backend embeds stored photos into a per-store pgvector index; nearest-product query | A |
| C | Visual match in billing | Object-without-barcode detection, crop, query B, cashier confirms | B |

A is independently useful: product lists and detail pages gain thumbnails.

## Decisions

| Decision | Choice | Reason |
|---|---|---|
| Object store | PostgreSQL `bytea`, separate table | One system to run; fine at per-store scale |
| Vector store (for B) | PostgreSQL `pgvector` | Same reason; kept behind an interface |
| Compute for B and C (v1) | Backend | Consistent results, easy to improve the model |
| Compute later | On-device model and index | Future plan; B/C must keep embedding and search behind narrow interfaces |
| Capture | Photos only, at most 5 per product | Simple, per-shot quality checks |
| Attachment | Product only | Cashier already picks the selling option after a match |
| Pack tags | **Not in v1** | Avoids wrong-pack preselection; a nullable column can be added later |
| Deletion | Hard delete | Roadmap exit gate: removable images are actually deleted |

## Data model

New table `product_images`, deliberately separate from `products` so product
reads never pull image bytes.

| Column | Type | Notes |
|---|---|---|
| `id` | uuid | Primary key |
| `store_id` | uuid | Owning store |
| `product_id` | uuid | Composite FK `(product_id, store_id)` to products, same ownership rule as barcode assignments |
| `content` | bytea | Server re-encoded JPEG, at most 512 KB |
| `thumbnail` | bytea | About 256 px JPEG |
| `content_type` | string | Always `image/jpeg` after re-encoding |
| `width`, `height`, `byte_size` | integer | Validated, set by the server |
| `content_sha256` | string(64) | Hash of the re-encoded content |
| `position` | integer | Display order; 0 is the primary photo |
| `created_by_user_id` | uuid, FK users | Actor |
| `created_at` | timestamptz | |

Constraints:

- Unique `(product_id, content_sha256)`; the same photo is never stored twice.
- Unique `(product_id, position)`.
- At most 5 rows per product, enforced in the service inside the transaction
  with the product row locked, so concurrent uploads cannot exceed the cap.
- `ON DELETE CASCADE` from the product, so deleting a product removes its photos.
- No tag, no soft delete, no history.

`products.image_key` is legacy and is left untouched. Product responses gain
`primary_image_id` (nullable) and `image_count`.

## API

All routes are store-scoped through `TenantContext`.

| Method | Path | Permission | Behavior |
|---|---|---|---|
| `POST` | `/api/v1/products/{id}/images` | `catalog.write` | Multipart, one image. Validates, re-encodes, strips metadata, creates thumbnail |
| `GET` | `/api/v1/products/{id}/images` | `catalog.read` | Metadata list ordered by `position` |
| `GET` | `/api/v1/products/{id}/images/{image_id}?size=thumb\|full` | `catalog.read` | Image bytes |
| `PUT` | `/api/v1/products/{id}/images/order` | `catalog.write` | Reorder; body is the full ordered id list |
| `DELETE` | `/api/v1/products/{id}/images/{image_id}` | `catalog.write` | Hard delete; positions are compacted |

### Errors

| Case | Response |
|---|---|
| Not JPEG/PNG, corrupt, or larger than limits | `422 invalid_image` |
| Product already has 5 photos | `409 image_limit_reached` |
| Same photo already on this product | `200` with the existing image (idempotent) |
| Product not found or belongs to another store | `404` |
| Missing `catalog.write` | `403` |
| Delete of an already-removed photo | `204` |

### Safety rules

- The server always re-encodes and strips metadata (EXIF, including GPS). It
  never stores or serves client-supplied bytes verbatim.
- Photos of an inactive or deleted product are never served.
- Image bytes are only served through authenticated, store-scoped routes.

## Flutter capture flow

**Placement:** a "Photos" block in the product form, between the identity fields
and "How is stock counted?". It is optional.

**Capture**

1. "Add photo" opens the camera through `image_picker`, with gallery fallback.
2. First-shot hint: "Pack front, filling the frame, plain background if you can."
3. The image is resized on the phone to at most 1024 px and encoded as JPEG
   (about 150 KB).

**Quality checks (on-device, warnings only):**

- Blur, using Laplacian variance. Failure shows "Photo is blurry, retake".
- Brightness, too dark or blown out.
- Both offer "Use anyway", because a shopkeeper in a dim shop may have no better
  option.

**Upload**

| Situation | Behavior |
|---|---|
| New product | Photos are held locally and uploaded in order after the product is saved. Nothing is created before Save |
| Existing product | Each photo uploads immediately with progress, retry and delete (with confirm) |
| Upload fails | Photo stays in the form as "not uploaded, retry"; never blocks saving the product |
| Duplicate retry | Server returns the existing image via the content hash |

**Permissions:** editable only with `catalog.write`; otherwise read-only
thumbnails. Camera permission denied shows a message and offers the gallery.

**Display:** product list and detail show the primary photo's thumbnail, fetched
by id with the auth header and cached in memory.

## Testing

**Backend (pytest, `bootstrap_test_store` style):**

- Upload, list, fetch thumbnail and full, reorder, delete.
- Cap of 5, including two concurrent uploads at 4 photos where only one wins.
- Duplicate hash returns the existing image.
- Cross-store isolation: store B cannot list, fetch or delete store A's photos.
- Permission checks for read-only users.
- Metadata stripped; oversized, wrong-type and corrupt files rejected.
- Deleting a product removes its photos.

**Flutter:**

- Photos block is read-only without `catalog.write`.
- New product uploads only after save, in order.
- Existing product: immediate upload, retry and delete.
- Blur and brightness checks as pure unit tests.
- A failed upload does not block saving.

## Infrastructure

- A migration adds `product_images`.
- `docker-compose.yml` moves to the `pgvector/pgvector` Postgres image and a
  later migration (sub-project B) enables the `vector` extension. Sub-project A
  itself does not require pgvector.

## Non-goals

- Embeddings, indexing, recognition (B and C).
- Video capture or frame extraction.
- Pack or selling-option tags.
- External object storage (S3/GCS) or CDN.
- Image editing, cropping or background removal in the app.
- Migrating `products.image_key`.

## Acceptance criteria

- A user with `catalog.write` can attach, reorder and delete up to 5 photos per
  product from the product form.
- A sixth photo is rejected, including under concurrency.
- No endpoint returns another store's image.
- Photos never block creating or saving a product.
- Deleting a photo or product removes its bytes from the database.
- Stored images contain no EXIF or GPS metadata.
