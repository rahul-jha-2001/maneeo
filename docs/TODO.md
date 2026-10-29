# Project TODO

Deferred, non-blocking work for the whole project. Play-release gates live in
[compliance/TODO-COMPLIANCE.md](compliance/TODO-COMPLIANCE.md); feature backlog
lives next to the relevant design doc.

## App size

### Download the DINOv2 model on first use instead of bundling it

**Status:** Deferred — size and UX, not a Play compliance blocker.

**Today.** `assets/models/dinov2-small.onnx` is 78.2 MiB compressed and is the
largest single entry in the App Bundle. The arm64 per-device download is
~119 MiB of Play's 200 MB limit, and a device also keeps an ~88 MB extracted
copy under the app support directory.

**Target.** Fetch the model over HTTPS on first use and keep everything else
the same:

- Pin the URL, SHA-256 and expected size in the app; reject any mismatch, and
  never fetch a model the build did not expect.
- Write to a temporary file, verify, then rename atomically to
  `getApplicationSupportDirectory()/models/<model id>.onnx`.
- Cache keyed by the model id (`dinov2-small-onnx-v1`).
- While the file is absent, keep the existing `ModelUnavailableException` path
  so photo matching falls back to the backend.

`OnnxImageEmbedder._OrtEmbeddingSession.open()` already loads the model from
that path, so only the first-time copy changes from `rootBundle.load` to a
download. Expected effect: arm64 download drops from ~119 MiB to ~41 MiB, and
the device stops storing both the compressed asset and the extracted copy.

**Decisions still open.**

- Host: Firebase Storage (no backend change, works in debug and sideloaded
  builds) versus Play Asset Delivery on-demand pack (Play-hosted, but
  Android-only plumbing that is awkward to exercise locally).
- Whether the download is Wi-Fi-only or allowed on any connection.
- Prompt, progress, cancel and retry UX for a 78 MB download.
