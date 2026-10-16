# ML Kit and CameraX Guidance for Camera-First Billing

## Is a full-screen preview with a draggable bill overlay technically feasible?

### Takeaway
A full-screen camera-first billing surface is feasible with the current Android-first Flutter stack. Making the preview visually larger does not by itself increase ML Kit's analysis cost when analysis resolution and scanner configuration stay fixed; the important caveat is that `BoxFit.cover` crops the visible preview, so the scan guide must stay accurately mapped to the analyzed camera frame.

### Cited Findings
- CameraX separates the `Preview` use case, which displays the camera stream, from `ImageAnalysis`, which provides CPU-accessible frames to analyzers. The two can be bound concurrently. — [CameraX architecture](https://developer.android.com/media/camera/camerax/architecture)
- CameraX `PreviewView` scales a preview to its container. `FILL_CENTER`, the default, fills the view while preserving aspect ratio and may crop image content; `FIT_CENTER` shows the full image but can letterbox it. — [CameraX preview guidance](https://developer.android.com/media/camera/camerax/preview)
- `mobile_scanner` exposes camera analysis resolution separately through `MobileScannerController.cameraResolution`, while the `MobileScanner` widget independently exposes `fit`, whose default is `BoxFit.cover`. — [`MobileScannerController` API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/MobileScannerController-class.html); [`MobileScanner` API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/MobileScanner-class.html)
- `mobile_scanner` 7.4.x builds separate CameraX preview and image-analysis use cases, defaults the requested analysis resolution to 1920×1080, and uses CameraX's `STRATEGY_KEEP_ONLY_LATEST`; therefore changing only the Flutter widget's screen dimensions does not request a higher analysis resolution. — [`mobile_scanner` Android implementation](https://github.com/juliansteenbakker/mobile_scanner/blob/master/android/src/main/kotlin/dev/steenbakker/mobile_scanner/MobileScanner.kt)
- CameraX documents coordinate transformation as non-trivial when mapping image-analysis coordinates to preview coordinates because crop rectangles and rotation must be accounted for. — [CameraX transform-output guidance](https://developer.android.com/media/camera/camerax/transform-output)

### Inferences
- The proposed edge-to-edge preview should not materially change recognition latency or ML inference load if the controller keeps the same analysis resolution, formats, and detection interval. It increases the number of display pixels Flutter/Android composites, not the dimensions of the frames ML Kit receives.
- The redesign may improve aiming because the shopkeeper sees a larger preview, but recognition quality still depends on focus, illumination, distance, and the barcode's pixel size in the analysis frame—not on how many logical pixels the preview occupies.
- The current app constructs `MobileScanner` without an explicit controller, so it uses package defaults: normal detection speed, 250 ms detection timeout, 1920×1080 requested resolution on Android, all formats, no auto-zoom, and `returnImage: false`. The redesigned screen should make these choices explicit rather than relying on defaults.
- `BoxFit.cover` is suitable for the visual mockup, but the final device test must verify that the drawn scan guide and accepted scan window coincide on tall/narrow devices and after rotation/inset changes.

### Gaps
- Neither Google nor `mobile_scanner` publishes a benchmark comparing a small Flutter preview widget with an edge-to-edge widget while holding analysis resolution constant. The conclusion that ML cost is unchanged follows from the documented separation of preview rendering and image analysis.
- The current `mobile_scanner` Android implementation uses a Flutter `SurfaceProducer`; public documentation does not promise which underlying Android composition path will be selected on every Flutter/device combination.

## What resolution, barcode formats, autofocus, zoom, and scan-window behavior should the design use?

### Takeaway
Use a bounded 1280×720 or 1920×1080 analysis stream, explicitly enable only retail formats needed by the product, preserve tap-to-focus, and evaluate Android auto-zoom on physical shop devices. Treat the scan window mainly as an acceptance and aiming region, not as a performance optimization.

### Cited Findings
- ML Kit says the smallest meaningful barcode unit should generally be at least two pixels wide (and tall for 2D codes); an EAN-13 barcode should ideally be at least 190 pixels wide in the input image. — [ML Kit barcode input guidance](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- ML Kit recommends typical input resolutions such as 1280×720 or 1920×1080 to scan from farther away. Lower resolution can reduce latency, but the barcode then needs to occupy more of the image. — [ML Kit barcode input guidance](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- ML Kit warns against camera-native resolution because 10+ megapixel images can cause very poor latency without improving accuracy; it says barcode detection usually requires no more than roughly two megapixels. — [ML Kit real-time performance guidance](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- ML Kit says restricting the detector to expected barcode formats improves detector speed. The supported retail-relevant formats include EAN-13, EAN-8, UPC-A, UPC-E, Code 128, Code 39, ITF, Codabar, QR, Data Matrix, Aztec, and PDF417. — [ML Kit scanner configuration](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- ML Kit states that poor focus reduces scan accuracy and provides an auto-zoom suggestion API that can zoom toward the most centered potential barcode when codes are too distant to decode. — [ML Kit barcode scanning](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- `mobile_scanner` exposes `scanWindow`, `tapToFocus`, explicit barcode `formats`, `cameraResolution`, and Android-only `autoZoom`. — [`mobile_scanner` package documentation](https://pub.dev/packages/mobile_scanner)
- In the Android implementation of `mobile_scanner`, ML Kit processes the `InputImage` before detected barcode bounds are checked against `scanWindow`; the window filters which decoded results are returned rather than cropping input before inference. — [`mobile_scanner` Android implementation](https://github.com/juliansteenbakker/mobile_scanner/blob/master/android/src/main/kotlin/dev/steenbakker/mobile_scanner/MobileScanner.kt)
- `mobile_scanner` maps the Flutter scan-window rectangle from widget space into camera-texture percentages, accounting for the widget's `BoxFit`; this mapping is why the window can remain correct over a scaled or cropped preview when configured properly. — [`mobile_scanner` scan-window API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/MobileScanner-class.html)

### Inferences
- For this product, begin with 1280×720 on lower-cost devices and verify real EAN/UPC/Code 128 labels at typical counter distance. Move to 1920×1080 only if small/distant codes fail materially; do not request native sensor resolution.
- A sensible initial format allow-list is EAN-13, EAN-8, UPC-A, UPC-E, Code 128, Code 39, ITF, Codabar, QR, and Data Matrix. Aztec/PDF417 should be enabled only if actual inventory uses them.
- Retain `tapToFocus: true`. Auto-zoom is promising for small or distant retail codes, but it should be evaluated for visual stability: repeated automatic zoom changes can be disorienting while the shopkeeper moves products rapidly.
- Because the scan window is a post-detection filter in the current Android plugin, making it smaller does not meaningfully save ML Kit CPU. Its value is interaction safety: it prevents a background barcode elsewhere on a shelf or counter from being accepted.
- Keep the active scan region fully above the collapsed bill drawer. When the drawer's height changes, update the accepted scan window only after the sheet settles, or use a fixed region in the unobscured upper camera area. Updating it continuously during every drag frame is unnecessary churn.

### Gaps
- Official sources do not provide a universally best analysis resolution or auto-zoom setting for Indian retail packaging; physical-device trials across glossy, curved, damaged, low-contrast, and very small labels remain required.
- ML Kit does not publish energy or latency numbers per barcode format, so the benefit of the precise allow-list must be measured on target devices.

## How should frame backpressure, duplicate handling, and detection cadence work?

### Takeaway
The pipeline should keep only the newest frame, avoid unrestricted detection, and retain the app's semantic duplicate gate. The existing `mobile_scanner` Android implementation already uses CameraX's recommended non-blocking latest-frame strategy, while its normal detection mode provides a 250 ms default interval.

### Cited Findings
- CameraX's non-blocking `STRATEGY_KEEP_ONLY_LATEST` keeps a one-frame buffer and overwrites an unprocessed pending frame with the newest one. This prevents a slow analyzer from blocking other camera use cases such as preview. — [CameraX image analysis](https://developer.android.com/media/camera/camerax/analyze)
- CameraX says blocking analysis can block the entire camera-device scope, including preview, when its queue fills. For a time-consuming analyzer, non-blocking frame dropping is the more appropriate mode. — [CameraX image analysis](https://developer.android.com/media/camera/camerax/analyze)
- ML Kit advises throttling detector calls when using Camera or Camera2, dropping frames while the detector is running, and closing the image once processing completes. — [ML Kit real-time performance guidance](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- ML Kit notes that streaming recognition can produce different results across frames and recommends waiting for a consecutive series of the same value when confidence matters. — [ML Kit real-time performance guidance](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- `mobile_scanner`'s `DetectionSpeed.normal` respects a configurable timeout between scans; the default timeout is 250 ms. `noDuplicates` analyzes every frame, and `unrestricted` has no restriction and can cause memory issues on older devices. — [`DetectionSpeed` API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/DetectionSpeed.html); [`MobileScannerController` API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/MobileScannerController-class.html)
- `mobile_scanner` 7.4.x uses `STRATEGY_KEEP_ONLY_LATEST` and closes each `ImageProxy` on every analyzer exit path. — [`mobile_scanner` Android implementation](https://github.com/juliansteenbakker/mobile_scanner/blob/master/android/src/main/kotlin/dev/steenbakker/mobile_scanner/MobileScanner.kt)

### Inferences
- Keep `DetectionSpeed.normal` and an approximately 250 ms detector interval initially. Do not use `unrestricted`; the POS does not benefit from callbacks on every possible frame.
- The existing app-level `ScanGate` remains valuable because detector throttling and business duplicate suppression solve different problems. A customer may present the same code across adjacent frames, while the app must prevent repeated bill mutations until its cooldown/session rules allow another unit.
- Do not require several identical EAN/UPC readings before every add unless physical testing finds false decodes. That would slow the high-frequency checkout loop; targeted stabilization can be introduced only for formats/devices that demonstrate ambiguity.

### Gaps
- There is no official false-decode rate for the application's device mix or barcode corpus. The balance between immediate acceptance and multi-frame confirmation requires telemetry or a controlled physical test set.

## How should the collapsed and expanded bill states manage the camera lifecycle?

### Takeaway
Keep scanning active only in the collapsed camera-first state. Pause or stop analysis when the bill is expanded, a selling-option/quantity sheet is open, checkout is active, the app backgrounds, the store or active bill changes, or a mutation is unresolved. Resume only when every pause reason has cleared.

### Cited Findings
- CameraX recommends binding camera use cases to a lifecycle so the camera state follows lifecycle transitions rather than relying on ad hoc start/stop calls. — [CameraX architecture](https://developer.android.com/media/camera/camerax/architecture)
- CameraX provides `clearAnalyzer()` or unbinding the analysis use case to stop image analysis. — [CameraX image analysis](https://developer.android.com/media/camera/camerax/analyze)
- `MobileScanner` can automatically pause and resume with application lifecycle changes through `useAppLifecycleState`, which defaults to `true`. — [`MobileScanner` API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/MobileScanner-class.html)
- `MobileScannerController` provides distinct `pause`, `start`, `stop`, and `dispose` operations. — [`MobileScannerController` API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/MobileScannerController-class.html)

### Inferences
- The current workspace already uses a set of scanner pause reasons. Preserve that model; a single boolean is unsafe because closing one sheet could resume scanning while the app remains backgrounded or another modal is still open.
- The expanded bill state should add a dedicated `billExpanded` pause reason. The camera preview can either freeze/disappear behind an opaque bill or be stopped; there is no UX benefit to continuing inference beneath a fully expanded cart.
- Avoid destroying and recreating the scanner widget for every small drag movement. Transition once when the sheet crosses and settles at its collapsed/expanded snap point. Rapid camera teardown/rebind cycles can cause black-frame delays and camera-session races even though the package exposes lifecycle controls.
- Use a persistent controller owned by the Billing page. On expanded state, call `pause()` or stop scanner analysis; on collapsed state, resume/start only after the drawer animation completes and all other pause reasons are absent. Dispose once when leaving the Billing workspace.
- If a half-expanded intermediate state is retained, scanning should already be paused because the moving overlay reduces aiming visibility and may intercept taps. Two stable states—collapsed and expanded—are simpler and safer than continuously active scanning through arbitrary sheet positions.

### Gaps
- The package API documents `pause()` but does not define its relative power savings versus `stop()` on every supported Android device. Measure both on the target phone and prefer the operation that releases analysis load without introducing unacceptable resume latency.
- The exact camera restart delay after expanding/collapsing depends on device hardware, Android version, and plugin implementation; no official cross-device latency figures were found.

## What rendering, battery, and thermal risks come from placing a draggable overlay over a live preview?

### Takeaway
The main additional risk is composition—not barcode inference. A mostly opaque, snap-state bill surface is feasible; large live blur, alpha effects over the entire camera, continuous sheet-driven rebuilds, and leaving analysis active while covered will cost more GPU/CPU and battery.

### Cited Findings
- CameraX says its default performance preview mode can use `SurfaceView`, which may be composed as a hardware overlay; avoiding the GPU path can reduce latency and platform power consumption. It notes this advantage is strongest when no other UI elements are above the video. — [CameraX preview implementation modes](https://developer.android.com/media/camera/camerax/preview)
- CameraX's compatible preview mode uses a `TextureView`, which blends into the view hierarchy and supports flexible transformations but adds an extra composition step. — [CameraX preview implementation modes](https://developer.android.com/media/camera/camerax/preview)
- Android documents that `TextureView` supports translucency, arbitrary rotations, and complex clipping but may be slower than `SurfaceView` because content is copied into the displaying view. — [`TextureView` API](https://developer.android.com/reference/android/view/TextureView)
- `mobile_scanner` documents that `returnImage` sends image bytes with barcode captures; its own controller documentation flags additional frame work for options such as image inversion. — [`MobileScannerController` API](https://pub.dev/documentation/mobile_scanner/latest/mobile_scanner/MobileScannerController-class.html)

### Inferences
- A small set of opaque or near-opaque overlays—header, bill strip, scan feedback, and collapsed drawer—should be acceptable. Full-screen backdrop blur or translucent bill rows would force expensive blending while also harming legibility over unpredictable packaging.
- Use an opaque expanded bill surface. Once expanded, stop/pause analysis and do not render an animated live camera underneath; this simultaneously improves readability, reduces distraction, and removes needless camera/ML work.
- Animate the drawer transform/extent, not the whole camera subtree. Isolate camera preview and static overlays with stable widget identity/RepaintBoundaries where useful so cart quantity changes do not recreate the camera texture.
- Do not enable `returnImage` for ordinary checkout scans. The billing flow needs the decoded value, not a full image payload.
- The camera-first UI should provide a torch control because low-light counters are common, but torch state should be explicit and reset when leaving Billing; continuous torch use is a direct battery and heat source.
- Because controls above a preview can reduce `SurfaceView` hardware-overlay opportunities, physical profiling is required on low/mid-tier Android phones. The design should avoid unnecessary effects so the system retains the most efficient composition path available.

### Gaps
- No primary source quantifies the extra power draw of a draggable Flutter overlay over `mobile_scanner` on representative low-cost Android hardware.
- Thermal impact depends on camera sensor, screen brightness, torch use, analysis resolution, GPU composition path, session length, and ambient temperature. It must be measured with Android Studio Energy Profiler/system traces and extended on-device checkout runs.

## Recommended implementation contract for this app

### Takeaway
Implement the mockup as two snap states over one stable scanner owner: collapsed means camera and analysis are active; expanded means the bill is opaque and analysis is paused. Configure scanning explicitly and verify coordinate mapping, scan reliability, resume latency, and heat on physical devices before rollout.

### Cited Findings
- ML Kit explicitly recommends its barcode-scanning API, rather than the simplified Google Code Scanner, for complex use cases requiring custom UI. — [ML Kit barcode scanning](https://developers.google.com/ml-kit/vision/barcode-scanning/android)
- The current Flutter package supports the controls needed for the proposed contract on Android: scan window, auto-zoom, tap-to-focus, resolution, formats, detection cadence, pause/resume, and lifecycle integration. — [`mobile_scanner` package documentation](https://pub.dev/packages/mobile_scanner)

### Inferences
- Recommended initial controller: back normal lens; 1280×720 or verified 1920×1080; `DetectionSpeed.normal`; 250 ms timeout; explicit retail-format allow-list; `returnImage: false`; `invertImage: false`; `tapToFocus: true`; Android auto-zoom behind a device-tested flag.
- Recommended collapsed state: edge-to-edge `BoxFit.cover` preview, stable centered scan window wholly above the drawer, readable opaque scrims behind text, active-bill identity always visible, torch control, durable last-added confirmation, and an entire tappable/drag-enabled drawer handle with an up arrow.
- Recommended expanded state: snap to an opaque bill surface, change the affordance to a down arrow, add `billExpanded` to pause reasons, stop accepting scan callbacks before the animation begins, and resume only after collapse finishes and all pause reasons clear.
- Required tests: scan-window mapping at representative aspect ratios; expansion immediately after detection; repeated expand/collapse; background while expanded/collapsed; permission denial; active-bill switch; sheets over scanner; rapid scan dedupe; torch cleanup; 200% text; and at least a 20–30 minute device run checking heat, frame smoothness, detection latency, and battery trend.
- The redesign should be treated as a presentation/lifecycle refactor, not a backend change. The current bill mutation and barcode-resolution contracts can remain unchanged.

### Gaps
- Final resolution, format list, auto-zoom behavior, and pause-versus-stop choice should remain provisional until tested with the actual phone and a representative basket of Indian retail products.
