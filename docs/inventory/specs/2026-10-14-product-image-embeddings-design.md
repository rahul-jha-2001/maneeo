# Suggest Products for Items Without a Barcode (Visual Recognition, Sub-project B)

**Status:** Proposed design (reduced scope), awaiting review
**Date:** 2026-10-14
**Scope:** Backend only: embed product photos, suggest likely barcode-less products for an image
**Depends on:** Sub-project A, `2026-10-14-product-images-design.md` (merged)
**Feeds:** Sub-project C, suggestions in the billing scanner (separate spec)

## Purpose

Most packaged FMCG goods carry a barcode and are handled by scanning. This
feature is for the items that do not: loose goods, local or unbranded products,
repackaged items. When a cashier holds one of these up, the app should suggest
the most likely products so the cashier can pick one with a single tap instead
of searching.

This is a showcase feature. It must be small, easy to understand, and cheap to
run. It suggests; the cashier always chooses.

**It is a fallback assist, not part of the billing path.** It is used only when
a scan finds no barcode, to save the cashier some taps when it can. Billing
must work exactly as it does today without it: if the model, the matcher or the
network is unavailable, slow, or returns nothing, the cashier's existing flow
(search, quick add) is unchanged and no error is shown to them.

This sub-project only produces the suggestion list for an image. It does not
detect an object in a live camera frame, change any app screen, or add anything
to a bill.

## Decisions

| Decision | Choice | Reason |
|---|---|---|
| What it is for | Products **without a barcode** only | Barcoded goods are already solved by scanning; restricting the candidates also makes suggestions far more accurate |
| Candidate pool | Active products of the store that have no active barcode assignment | See above |
| Compute | Backend, CPU | Simple |
| Model | Small image-embedding model through ONNX Runtime (default candidate: DINOv2-small, 384-dim), behind an `ImageEmbedder` interface | No training, no PyTorch, replaceable |
| Vector storage | An `embedding` column on the existing `product_images` table; similarity computed in-process | A store has tens to hundreds of barcode-less products, so no vector database, extension or extra container is needed |
| Search | Exact cosine similarity over the store's candidate photos | Full recall at this size, trivially correct |
| Embedding timing | When a barcode-less product's photo is saved, off the event loop. Never at match time | Matching stays fast and read-only; no queue or worker |
| Auto-add | Never; a match is a suggestion | Cashier confirms |
| Billing dependency | None. Billing never waits on, requires or fails because of this feature | It is a convenience; the existing flow is the guarantee |

If this feature outgrows a few thousand photos per store, the vectors move to a
proper vector database behind the same `ProductMatcher` interface. That is out
of scope here.

## Components

A new package `backend/src/visual/`.

| Unit | Responsibility | Interface |
|---|---|---|
| `ImageEmbedder` | Image bytes to an L2-normalised vector | `embed(data: bytes) -> list[float]`, `model_id: str`, `dim: int` |
| `ProductMatcher` | The only thing the rest of the app uses | `index_image(image_id)`, `match(store_id, data: bytes, k=5) -> list[Match]` |
| `OnnxEmbedder` | The v1 `ImageEmbedder`: resize 256, centre-crop 224, ImageNet normalisation, CPU inference, L2-normalise | |

Model weights are not committed. `scripts/fetch_embedding_model.py` downloads
the ONNX file to `EMBEDDING_MODEL_PATH` and writes its source URL and licence
next to it. The licence is confirmed permissive for commercial use when the
file is fetched.

## Data

Migration on `product_images`:

| New column | Type | Notes |
|---|---|---|
| `embedding` | bytea, nullable | 384 float32 values, little endian (1,536 bytes), loaded only by the matcher |
| `embedding_model` | string, nullable | Model id the vector came from |

The column is `deferred` on the ORM model, like the image blobs, so ordinary
photo reads never load it. A deleted photo takes its embedding with it, so no
separate cleanup is needed.

## Behaviour

### Indexing

A photo is embedded when its product has no active barcode assignment:

1. **On upload.** `ProductImageService.upload` commits the photo (unchanged),
   then, if the product has no active barcode assignment, calls `index_image`
   in the thread pool. A product that has a barcode is not embedded.
2. **When a product becomes barcode-less.** Clearing a product's barcode embeds
   that product's photos that have no embedding yet.
3. **Existing photos.** Photos uploaded before this feature exist without an
   embedding. `python -m src.visual.embed_missing` embeds the photos of
   barcode-less products that have none. It is run by hand once; nothing runs it
   automatically.
4. If embedding fails, the photo stays saved with a null embedding and the error
   is logged. **An embedding failure never fails or rolls back an upload or a
   barcode change.**

Embedding never happens while serving a match request.

### Matching

`POST /api/v1/product-matches`, multipart with one image. Permission
`catalog.read`; requires `X-Store-ID`.

```json
{ "model_id": "dinov2-small-onnx-v1",
  "matches": [
    { "product_id": "uuid", "score": 0.91 },
    { "product_id": "uuid", "score": 0.78 } ] }
```

1. Load the candidate photos: active products in the store with no active
   barcode assignment, selecting only `(product_id, embedding)` where the
   embedding is present and comes from the current model.
2. Embed the query image, score every candidate photo by cosine similarity, take
   the best score per product, return the top `k` (default 5) at or above
   `MATCH_MIN_SCORE`.

Rules:

- Only the caller's store is ever searched.
- No candidates, or none above the minimum score, returns `matches: []`.
- A barcode-less product whose photos have no embedding yet is simply not
  suggested; the match request never creates embeddings.
- A returned id is a suggestion; no billing route accepts it as a bill line.
- The caller (phase C) treats `503`, timeouts and empty results as "no
  suggestions" and shows nothing; it must not block or delay the normal flow
  while waiting.
- The first result is not guaranteed to be right. Callers show several.

### Errors

| Case | Response |
|---|---|
| Not an image, corrupt or too large | `422 invalid_image` (reuses phase A processing) |
| Model file missing or unreadable | `503 matching_unavailable` |
| Missing permission | `403` |

## Infrastructure

- New backend dependencies: `onnxruntime`, `numpy`.
- New settings: `EMBEDDING_MODEL_PATH`, `MATCH_MIN_SCORE`.
- No new container, database or database extension.

## Testing

- **Embedder:** vector length 384 and unit norm; the same image gives the same
  vector; non-image input raises `InvalidImageException`. Tests that need the
  real model are skipped with a clear reason when the file is absent; the
  matcher is otherwise tested with a fake `ImageEmbedder`.
- **Matcher:** ranking by similarity; best score per product; excludes products
  that have a barcode, inactive products and other stores' products;
  `MATCH_MIN_SCORE` cuts weak matches; photos with no embedding are skipped and
  a match request writes nothing to the database.
- **Upload:** a photo of a barcode-less product gets an embedding; a photo of a
  product that has a barcode does not; a failing embedder still returns `201`
  and leaves the embedding null.
- **Barcode cleared:** clearing a product's barcode embeds its photos that have
  none; adding a barcode leaves existing embeddings untouched but excludes the
  product from matches.
- **embed_missing command:** embeds only barcode-less products' photos without an
  embedding, and is safe to re-run.
- **API:** permissions, cross-store isolation, `422` and `503`.
- **Deletion:** deleting a photo removes its embedding.
- Tests that touch a database use a test database (`backend/scripts/run_tests.sh`),
  never the development database.

## Non-goals

- A vector database, `pgvector`, an approximate-nearest-neighbour index, a
  background backfill service, a reconcile job, or embedding at match time.
- Recognising barcoded products or telling apart sizes of one branded product.
- Detecting or cropping an object in a live camera frame (phase C).
- Any Flutter change.
- Feedback capture, search by name, fine-tuning, or an on-device model.
- A formal model benchmark. A one-off check of the chosen model on a handful of
  the owner's own photos of barcode-less items is enough for a showcase.

## Acceptance criteria

- Uploading a photo of a barcode-less product stores its embedding; uploading
  a photo of a product that has a barcode does not.
- A match request never writes to the database.
- Matching a different photo of that product returns it among the top 5 on a
  small hand-made check set of the owner's own items; the observed result is
  written in the pull request description.
- A product that has a barcode, an inactive product, or another store's product
  never appears in a match.
- An embedding failure never blocks a photo upload or a product save.
- With the matcher disabled, unconfigured or failing, every billing flow behaves
  exactly as before this feature.
- Deleting a photo removes its embedding.
- No match response can be used to add an item to a bill.
