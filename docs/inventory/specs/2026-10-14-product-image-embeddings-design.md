# Product Image Embeddings and Matching (Visual Recognition, Sub-project B)

**Status:** Proposed design, awaiting review (revised after external research)
**Date:** 2026-10-14
**Scope:** Backend only: embedding generation, vector storage, a product-match query, backfill and an evaluation harness
**Depends on:** Sub-project A, `2026-10-14-product-images-design.md` (merged)
**Feeds:** Sub-project C, visual match in billing (separate spec)
**Parent roadmap:** Milestone 3, `docs/plans/2026-10-06-long-term-product-roadmap.md`

## Purpose

Make the stored product photos searchable. Given an image of a product, return
the store's nearest products with a score and a confidence band, so a later
phase can show the cashier a short list to confirm.

This sub-project does **not** detect objects in a live camera feed, crop them,
change any app screen, or add anything to a bill.

## Sequencing

| # | Sub-project | Delivers | Depends on |
|---|---|---|---|
| A | Product images | Capture, store, serve photos | none (done) |
| **B** | **Embedding index (this spec)** | Embed photos, vector store, match query | A |
| C | Visual match in billing | Object detection and crop, call B, cashier confirms | B |

## Decisions

| Decision | Choice | Reason |
|---|---|---|
| Compute (v1) | Backend, CPU | Consistent results, easy to improve |
| Compute (later) | On-device model and index | Stated future plan; B must keep model and store behind interfaces. Feasibility of any chosen model on a phone is **to be validated**; it is not assumed |
| Embedding model | **Chosen by measurement** on the owner's own photos. Default candidate: DINOv2-small, 384-dim, via ONNX Runtime (no PyTorch). Also evaluated: CLIP ViT-B/32 and a MobileNet-class baseline | Public evidence on retail instance recognition is mixed and no head-to-head result exists; backbone choice matters less than fine-tuning, so measure before committing |
| Fine-tuning | None in v1 | Roadmap constraint |
| Vector store (dev) | pgvector in a **separate** Postgres container | Simplest for dev; leaves the main database untouched |
| Vector store (production) | A proper vector database, chosen later | Stated by the owner; `VectorStore` is an interface |
| Embedding timing | Inline after upload, off the event loop, never blocking the upload | No queue or worker needed |
| Match granularity | Per product, best score over its photos | Billing acts on products, not photos |
| Auto-add | Never; a match is a suggestion | Roadmap exit gate |

## Model selection (first deliverable of B)

Before the index is built around a model, the candidates are compared on the
same labelled photos using the evaluation harness (below).

**How the product will actually be photographed.** Shopkeepers will mostly
photograph the pack front, or the part of it that carries a label. At billing,
the camera will often see only part of the pack, not the whole front. The
evaluation therefore uses three query sets, reported separately:

| Query set | What it simulates | Source |
|---|---|---|
| **Front / label** | A clean view of the front or label | Shopper photos filtered to front or label views |
| **Partial** | Part of the pack in the crosshair (35 to 60 percent of the front, plus a central label band) | Deterministic crops of each gallery front image |
| **Any view** (diagnostic only) | Backs, sides and clutter | All shopper photos; a pessimistic floor, not a target |

Steps:

1. Collect a labelled set from real packs: at least 10 products, each with 3 or
   more photos taken the way a shopkeeper would (different angle, light and
   background). Hold one photo per product out as the query. A public starter
   set of 25 Indian FMCG products is used until the owner's own photos exist.
2. Run each candidate through `scripts/eval_retrieval.py` for each query set and
   record top-1, top-5, and the score distributions of correct and incorrect
   matches.
3. Also evaluate **multi-crop indexing**: embedding each stored photo as the
   full image plus a few overlapping crops (all keyed to the same `image_id`),
   which should help when the query shows only part of the pack. It is adopted
   only if it improves the Partial set without lowering the Front / label set.
4. Record the comparison and the chosen `model_id` and indexing mode in
   `docs/inventory/research/` so the decision can be revisited.

Expectations, from published retail-retrieval results and from the nature of
packaging: top-5 is good while top-1 is weak when packs differ only in size or
flavour. Packs of one brand line often **share the same label and differ only
in size** (for example Sprite 250 ml and 2.25 L, Parle-G 75 g and 100 g); no
image model can separate those from the label alone. The selection criterion is
therefore **top-5 accuracy on the Front / label and Partial sets first, top-1
second**, plus CPU latency. Resolving which size was meant is left to the
cashier's confirmation of the selling option (phase C).

## Components

A new package `backend/src/visual/`.

| Unit | Responsibility | Interface |
|---|---|---|
| `ImageEmbedder` | Image bytes to an L2-normalised vector | `embed(data: bytes) -> list[float]`, `model_id: str`, `dim: int` |
| `VectorStore` | Hold and search vectors; knows nothing about products or billing | `upsert(store_id, product_id, image_id, model_id, vector)`, `delete_image(store_id, image_id)`, `delete_product(store_id, product_id)`, `search(store_id, model_id, vector, k) -> list[VectorHit]` |
| `MatchService` | Orchestrates the above for the rest of the app | `index_image`, `forget_image`, `forget_product`, `match` |
| `ObjectCropper` (seam) | Isolate the product in a frame | `crop(data: bytes) -> bytes`; identity in B, implemented in C |

`OnnxDinoV2Embedder` is the default-candidate `ImageEmbedder`: resize to 256,
center-crop to 224, normalise with ImageNet mean and standard deviation, run on
CPU through `onnxruntime`, L2-normalise the output. Other candidates (for
example CLIP ViT-B/32) are further `ImageEmbedder` implementations; the one
selected by the model-selection step is the v1 default.

`PgVectorStore` is the dev `VectorStore`. It uses its own connection URL and
never joins to the main database.

Model weights are **not** committed. `scripts/fetch_embedding_model.py`
downloads the ONNX file to `EMBEDDING_MODEL_PATH` and records its source URL
and licence next to it. The licence must be confirmed as permissive for
commercial use when the model is fetched.

## Data

### Vector database (separate container), table `image_embeddings`

| Column | Type | Notes |
|---|---|---|
| `image_id` | uuid | Primary key together with `model_id`; **no foreign key** |
| `model_id` | string | e.g. `dinov2-small-onnx-v1`; a model change never mixes vectors |
| `store_id` | uuid | Every query filters by it |
| `product_id` | uuid | |
| `embedding` | `vector(384)` | L2-normalised |
| `created_at` | timestamptz | |

Search is exact cosine distance within one `(store_id, model_id)`. A store holds
tens to a few thousand photos, so **no approximate-nearest-neighbour (HNSW or
IVF) index is used**: pgvector's HNSW applies filters after the index scan and
can silently lose results for a selective tenant filter, while an exact scan
has full recall. A B-tree index on `(store_id, model_id)` is created so a query
reads only that store's vectors. An integration test asserts the query plan
uses this index rather than a full-table scan.

### Main database, table `product_images` (migration)

| New column | Type | Notes |
|---|---|---|
| `embedding_status` | `pending` \| `ready` \| `failed` | Default `pending` |
| `embedding_model` | string, nullable | Model id of the stored vector |

## Behaviour

### Indexing

1. `ProductImageService.upload` commits the photo (unchanged).
2. It then calls `MatchService.index_image` in the thread pool, applying
   `ObjectCropper` first.
3. On success the status becomes `ready`; on failure it becomes `failed` and the
   error is logged. **An embedding failure never fails or rolls back the upload.**
4. Deleting a photo calls `forget_image`; deactivating or deleting a product
   calls `forget_product`. A reconcile pass removes vectors whose photo no
   longer exists, because the vector store has no foreign key.

### Match API

`POST /api/v1/product-matches`, multipart with one image. Permission
`catalog.read`; requires `X-Store-ID`.

```json
{ "model_id": "dinov2-small-onnx-v1",
  "matches": [
    { "product_id": "uuid", "image_id": "uuid", "score": 0.91, "confidence": "high" },
    { "product_id": "uuid", "image_id": "uuid", "score": 0.78, "confidence": "medium" } ] }
```

- Results are per product: the best score across its photos, at most 5.
- Inactive products are dropped by joining back to the main database.
- `confidence` is `high`, `medium` or `low` from two thresholds in settings.
  They start conservative and are set from the evaluation harness.
- No photos in the store returns `matches: []`, never an error.
- A returned id is a suggestion. It is not accepted by any billing route.
- Expect the top candidate to be wrong often when products differ only in pack
  size or flavour. The API therefore always returns several candidates with
  scores, and the caller must not treat the first as the answer.

### Errors

| Case | Response |
|---|---|
| Not an image, corrupt, or too large | `422 invalid_image` (reuses phase A processing) |
| Model file missing or vector store unreachable at match time | `503 matching_unavailable` |
| Missing permission | `403` |
| Embedding failure at upload | Upload succeeds; photo marked `failed` |

### Backfill and evaluation

- `python -m src.visual.backfill` embeds every `pending` or `failed` photo and
  runs the reconcile pass. It is safe to re-run.
- `scripts/eval_retrieval.py <folder>` takes labelled photos
  (`<product>/<photo>.jpg`) and reports top-1 and top-5 accuracy plus the score
  distribution of correct and incorrect matches, used to choose thresholds.

## Infrastructure

- `docker-compose.yml` gains a `vector-db` service on `pgvector/pgvector:pg17`
  with its own volume and port, and a startup script enabling the `vector`
  extension. The existing `postgres` service is not changed.
- New settings: `VECTOR_DATABASE_URL`, `EMBEDDING_MODEL_PATH`,
  `MATCH_HIGH_THRESHOLD`, `MATCH_MEDIUM_THRESHOLD`.
- New backend dependencies: `onnxruntime`, `numpy`, `pgvector` (and a psycopg
  connection for the vector database).

## Testing

- **Embedder:** deterministic output shape and normalisation; the same image
  twice gives the same vector; a non-image raises `InvalidImageException`.
  Model-dependent tests are skipped with a clear reason when the model file is
  absent.
- **VectorStore:** upsert, search ordering, store isolation (a vector from
  store A never appears for store B), delete by image and by product.
- **MatchService:** per-product aggregation, inactive products excluded, empty
  store, failure of the store or embedder maps to the documented behaviour.
- **Upload integration:** a photo upload results in a `ready` row and a vector;
  a failing embedder still returns 201 with status `failed`.
- **API:** permissions, cross-store isolation, `422` and `503` cases.
- **Backfill:** idempotent; embeds only pending/failed; reconcile removes
  orphaned vectors.
- Tests that touch a database must use a test database, never the development
  database (`backend/scripts/run_tests.sh`).

## Non-goals

- Object detection, cropping or background removal (phase C fills the seam).
- Any Flutter change.
- Feedback capture for accepted and rejected matches (phase C).
- Search by name, category or favourites.
- Fine-tuning or training a model; on-device inference.
- Choosing or building the production vector database.
- An approximate-nearest-neighbour index (see Data for why exact search is used).
- Telling look-alike variants apart (pack size, flavour) beyond what the
  embedding provides. Disambiguation through the product's selling options, or
  text read from the pack, belongs to sub-project C or later.
- Claiming or building an on-device model; its feasibility is to be validated
  separately.

## Acceptance criteria

- Uploading a photo produces a vector in the vector store, and the photo's
  `embedding_status` is `ready`.
- The embedding model was chosen from at least two candidates by running them
  on the same labelled photos, and the comparison and the choice are recorded
  in `docs/inventory/research/`.
- Matching a different photo of a stored product returns that product in the
  top 5 on the Front / label and Partial query sets, with the measured top-1
  and top-5 accuracy for each set recorded in the evaluation report. The target
  value is agreed with the owner after the first measurement; the report must
  show variants that share a label separately.
- The search query plan for a store uses the `(store_id, model_id)` index.
- A store never receives another store's product in a match.
- Deleting a photo or product removes its vectors; the reconcile pass leaves no
  vector without a photo.
- An embedding or vector-store failure never blocks a photo upload or a product
  save.
- Embedding one photo on the development machine takes under 500 ms at the 95th
  percentile; the measured value is recorded in the evaluation report.
- No match response can be used to add an item to a bill.
