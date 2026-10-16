# Single-camera scanner on the camera-first billing screen

**Status:** Implemented behind a switch, off by default. Needs device verification.
**Date:** 2026-10-16
**Builds on:** `2026-10-15-single-camera-scanner-design.md` (the first attempt, built before the camera-first redesign and never merged) and the camera-first billing screen on `main`.

## Why

`mobile_scanner` only hands the app a frame when it finds a barcode, so the app
cannot look at frames without one. Suggestions therefore needed a Suggest tap.
Reading the camera stream directly gives every frame.

## Behaviour (switch `SINGLE_CAMERA_SCANNER=true`)

- One `camera` stream replaces `mobile_scanner` on the billing screen. Barcodes
  are scanned with ML Kit; one is accepted only when its centre is inside the
  aim window (the same window `mobile_scanner` used), so a neighbouring pack is
  not scanned.
- Frames with no barcode in the window: object detection on the whole camera view, on every 3rd frame,
  only once nothing was read for 1 s. Any object ML Kit finds in the view (it
  returns the most prominent one), steady for 1 s, triggers one suggestion. The
  corner frame limits barcodes only, not objects.
  It fires again only after the object has left for 2 s (checks come about once every 0.75 s, so one missed check must not reset it).
- The trigger takes a photo from the running camera (no handover), then the
  existing path: crop, `/api/v1/product-matches`, chips.
- The Suggest button stays as a manual trigger; with the switch on it also takes
  the photo from the running camera.
- A barcode scan, bill switch or dismissing the chips drops an in-flight result.
- Torch, tap-to-focus, pause (analysis off, camera on) and permission denial are
  handled by `SingleCameraScanner` and `SingleCameraController`.

With the switch off nothing changes: `mobile_scanner` and the Suggest button as
before.

## Parts

- `scanner/application/scan_frame_pipeline.dart`: pure decision logic.
- `scanner/application/frame_geometry.dart`: maps ML Kit boxes to the widget and
  decides whether an object is in the aim window.
- `scanner/application/single_camera_controller.dart`: torch and photo.
- `scanner/presentation/single_camera_scanner.dart`: camera, ML Kit, preview.
- `SuggestionController.suggestFrom`; `billing_page.dart` wiring.

## Not verified yet

`takePicture` while the image stream runs; false-trigger rate and heat with a
1 s steady time; iOS (frame rotation uses the sensor orientation only).
