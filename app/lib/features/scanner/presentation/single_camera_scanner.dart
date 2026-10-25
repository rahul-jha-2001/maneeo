import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/config/feature_flags.dart';
import 'package:maneeo/features/scanner/application/camera_failure.dart';
import 'package:maneeo/features/scanner/application/camera_lifecycle_coordinator.dart';
import 'package:maneeo/features/scanner/application/frame_geometry.dart';
import 'package:maneeo/features/scanner/application/frame_throttle.dart';
import 'package:maneeo/features/scanner/application/indian_retail_barcode_policy.dart';
import 'package:maneeo/features/scanner/application/image_stream_switch.dart';
import 'package:maneeo/features/scanner/application/scanner_formats.dart';
import 'package:maneeo/features/scanner/application/scan_frame_pipeline.dart';
import 'package:maneeo/features/scanner/application/scan_gate.dart';
import 'package:maneeo/features/scanner/application/scan_intake_coordinator.dart';
import 'package:maneeo/features/scanner/application/single_camera_controller.dart';
import 'package:maneeo/features/scanner/presentation/barcode_scan_window.dart';
import 'package:maneeo/features/scanner/presentation/barcode_scanner_view.dart'
    show CornerScanFrame;

/// One camera for both jobs: reads barcodes inside the aim window on every
/// frame, and tells the page when an object without a barcode has stayed in the
/// window, so products can be suggested without a tap and without giving up the
/// camera.
class SingleCameraScanner extends StatefulWidget {
  const SingleCameraScanner({
    required this.controller,
    required this.onDetected,
    required this.onObjectSteady,
    this.analysisEnabled = true,
    this.detectObjects = false,
    this.frameAnalysisInterval = FrameThrottle.defaultInterval,
    this.enableFeedback = false,
    this.onPermissionDenied,
    this.lifecycle,
    this.onCameraFailure,
    super.key,
  });

  final SingleCameraController controller;
  final AsyncBarcodeHandler onDetected;
  final ValueChanged<StillGrabber> onObjectSteady;

  /// False while the bill is open, a sheet is up or a scan is being handled:
  /// the camera keeps running but frames are not analysed.
  final bool analysisEnabled;
  final bool enableFeedback;

  /// Runs object detection for the automatic suggestion trigger. Off by
  /// default: the detector is not even created, so barcode scanning does no
  /// object work.
  final bool detectObjects;

  /// Minimum gap between analysed frames (about 9 fps by default).
  final Duration frameAnalysisInterval;
  final VoidCallback? onPermissionDenied;

  /// Test seam: an injected lifecycle owns the native camera actions. When
  /// null, the widget constructs a [CameraLifecycleCoordinator] around its own
  /// initialize/start-stream and stop/dispose actions.
  final CameraLifecycle? lifecycle;

  /// Reports the current camera failure, or `null` once the camera works again
  /// (for example after a restart following backgrounding). Diagnostics never
  /// reach this callback.
  final CameraFailureSink? onCameraFailure;

  @override
  State<SingleCameraScanner> createState() => _SingleCameraScannerState();
}

ResolutionPreset _preset(ScannerResolution resolution) => switch (resolution) {
  ScannerResolution.low => ResolutionPreset.low,
  ScannerResolution.medium => ResolutionPreset.medium,
  ScannerResolution.high => ResolutionPreset.high,
};

class _SingleCameraScannerState extends State<SingleCameraScanner>
    with WidgetsBindingObserver {
  final _gate = ScanGate();
  late final ScanIntakeCoordinator _intake;
  late final _throttle = FrameThrottle(interval: widget.frameAnalysisInterval);
  CameraController? _camera;
  CameraDescription? _description;
  BarcodeScanner? _barcodes;
  ObjectDetector? _objects;
  ScanFramePipeline<InputImage>? _pipeline;
  ImageStreamSwitch? _stream;
  CameraFailure? _failure;
  Size _viewport = Size.zero;
  Size _upright = Size.zero;
  bool _busy = false;
  bool _disposed = false;
  int _generation = 0;
  int _nativeGeneration = 0;
  late final CameraLifecycle _lifecycle;
  late final bool _ownsLifecycle;

  Rect get _aim => calculateBarcodeScanWindow(
    _viewport,
    layout: BarcodeScanWindowLayout.cameraFirst,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _intake = ScanIntakeCoordinator(
      gate: _gate,
      isEnabled: () => widget.analysisEnabled && !_disposed,
      acceptsBarcode: acceptsIndianRetailBarcode,
      onAccepted: (barcode) async {
        // Feedback belongs to an accepted dispatch only.
        if (widget.enableFeedback) {
          HapticFeedback.mediumImpact();
          SystemSound.play(SystemSoundType.click);
        }
        await widget.onDetected(barcode);
      },
    );
    final injected = widget.lifecycle;
    if (injected != null) {
      _lifecycle = injected;
      _ownsLifecycle = false;
    } else {
      _ownsLifecycle = true;
      _lifecycle = CameraLifecycleCoordinator(
        start: (report) => _startNative(report),
        stop: _stopNative,
        onFailure: _recordFailure,
      );
    }
    unawaited(_setActive(true));
  }

  @override
  void didUpdateWidget(SingleCameraScanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.analysisEnabled != widget.analysisEnabled) {
      if (!widget.analysisEnabled) _intake.clear();
      unawaited(_applyAnalysis(widget.analysisEnabled));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_setActive(true));
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(_setActive(false));
    }
  }

  Future<void> _setActive(bool active) async {
    if (_disposed) return;
    final generation = ++_generation;
    bool isActive;
    try {
      isActive = await _lifecycle.setActive(active);
    } on Object catch (error) {
      if (_disposed || generation != _generation) return;
      debugPrint('SingleCameraScanner lifecycle failed: $error');
      _recordFailure(
        CameraFailure(CameraFailureKind.restartFailed, debugCause: error),
      );
      return;
    }
    if (_disposed || generation != _generation || !active) return;
    if (isActive) {
      _clearFailure();
    } else {
      _recordFailure(const CameraFailure(CameraFailureKind.restartFailed));
    }
  }

  Future<void> _applyAnalysis(bool enabled) async {
    final stream = _stream;
    if (stream == null) return;
    await stream.request(on: enabled);
    if (!enabled || !stream.startFailed || _disposed) return;
    _recordFailure(const CameraFailure(CameraFailureKind.restartFailed));
  }

  Future<void> _retry() async {
    if (_disposed) return;
    final failure = _failure;
    if (failure == null) return;
    if (failure.opensSettings) {
      // The settings route is wired by the Billing recovery UI.
      widget.onPermissionDenied?.call();
      return;
    }
    final generation = ++_generation;
    bool retried;
    try {
      retried = await _lifecycle.retry();
    } on Object catch (error) {
      if (_disposed || generation != _generation) return;
      _recordFailure(
        CameraFailure(CameraFailureKind.restartFailed, debugCause: error),
      );
      return;
    }
    if (_disposed || generation != _generation) return;
    if (retried) {
      _clearFailure();
    } else {
      _recordFailure(const CameraFailure(CameraFailureKind.restartFailed));
    }
  }

  void _recordFailure(CameraFailure? failure) {
    if (_disposed) return;
    // A refused permission is the cause worth showing; a restart failure that
    // follows it would hide the action the cashier must take.
    if (failure != null &&
        failure.kind == CameraFailureKind.restartFailed &&
        _failure?.kind == CameraFailureKind.permissionDenied) {
      return;
    }
    if (identical(_failure, failure)) return;
    if (mounted) {
      setState(() => _failure = failure);
    } else {
      _failure = failure;
    }
    // Publish success (`null`) as well as failure so the workspace can clear a
    // denial only after this scanner's camera has started again.
    widget.onCameraFailure?.call(failure);
  }

  void _clearFailure() => _recordFailure(null);

  /// Creates and starts the native camera. Runs inside
  /// [CameraLifecycleCoordinator], which serializes it against [_stopNative].
  Future<void> _startNative(CameraFailureSink report) async {
    if (_disposed) return;
    final generation = ++_nativeGeneration;
    CameraController? camera;
    BarcodeScanner? barcodes;
    ObjectDetector? objects;
    ImageStreamSwitch? stream;
    try {
      final cameras = await availableCameras();
      if (_disposed || generation != _nativeGeneration) return;
      if (cameras.isEmpty) throw CameraException('none', 'No camera');
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      camera = CameraController(
        back,
        _preset(kScannerResolution),
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await camera.initialize();
      if (_disposed || generation != _nativeGeneration) {
        await _releaseParts(camera: camera);
        return;
      }
      barcodes = BarcodeScanner(formats: singleCameraBarcodeFormats);
      objects = widget.detectObjects
          ? ObjectDetector(
              options: ObjectDetectorOptions(
                // Single-image mode: stream mode tracks objects across
                // consecutive frames and returns nothing when it is only asked
                // about every third one.
                mode: DetectionMode.single,
                classifyObjects: false,
                multipleObjects: false,
              ),
            )
          : null;
      final pipeline = ScanFramePipeline<InputImage>(
        readBarcode: (input) => _readBarcode(barcodes!, input),
        hasObject: objects == null
            ? null
            : (input) => _hasObject(objects!, input),
      );
      final started = camera;
      // Frames are copied into Dart only while analysis is on; the preview and
      // takeStill() keep working with the stream stopped.
      stream = ImageStreamSwitch(
        start: () => started.startImageStream(_onFrame),
        stop: () => started.stopImageStream(),
        onError: (error, _) =>
            debugPrint('SingleCameraScanner image stream: $error'),
      );
      await stream.request(on: widget.analysisEnabled);
      if (_disposed || generation != _nativeGeneration) {
        stream.dispose();
        await _releaseParts(
          camera: camera,
          barcodes: barcodes,
          objects: objects,
        );
        return;
      }
      if (stream.startFailed) {
        // The preview alone would look fine while nothing scans: report a
        // restart failure instead of leaving a silently dead preview.
        throw CameraException('stream', 'Image stream did not start');
      }
      _description = back;
      _barcodes = barcodes;
      _objects = objects;
      _pipeline = pipeline;
      _stream = stream;
      _camera = camera;
      widget.controller.attach(camera);
      if (mounted) setState(() {});
    } on CameraException catch (error) {
      debugPrint('SingleCameraScanner failed to start: ${error.code}');
      stream?.dispose();
      await _releaseParts(camera: camera, barcodes: barcodes, objects: objects);
      if (_disposed || generation != _nativeGeneration) return;
      if (error.code.startsWith('CameraAccessDenied')) {
        widget.onPermissionDenied?.call();
        report(
          CameraFailure(CameraFailureKind.permissionDenied, debugCause: error),
        );
      } else {
        report(CameraFailure(CameraFailureKind.unavailable, debugCause: error));
      }
      rethrow;
    } on Object catch (error) {
      debugPrint('SingleCameraScanner failed to start: $error');
      stream?.dispose();
      await _releaseParts(camera: camera, barcodes: barcodes, objects: objects);
      if (_disposed || generation != _nativeGeneration) return;
      report(CameraFailure(CameraFailureKind.unavailable, debugCause: error));
      rethrow;
    }
  }

  /// Stops the stream and releases the native controller. The next activation
  /// creates a fresh [CameraController] instead of assuming the old one can be
  /// restarted.
  Future<void> _stopNative() async {
    _nativeGeneration++;
    final camera = _camera;
    final barcodes = _barcodes;
    final objects = _objects;
    final stream = _stream;
    _camera = null;
    _barcodes = null;
    _objects = null;
    _pipeline = null;
    _stream = null;
    if (camera != null) {
      final torchWasOn = widget.controller.torchOn.value;
      widget.controller.detach(camera);
      stream?.dispose();
      try {
        if (torchWasOn) await camera.setFlashMode(FlashMode.off);
      } on Object {
        // best effort
      }
      try {
        await camera.stopImageStream();
      } on Object {
        // already stopped
      }
      await _releaseParts(camera: camera);
    }
    await barcodes?.close();
    await objects?.close();
  }

  Future<void> _releaseParts({
    CameraController? camera,
    BarcodeScanner? barcodes,
    ObjectDetector? objects,
  }) async {
    if (camera != null) {
      try {
        await camera.stopImageStream();
      } on Object {
        // not streaming
      }
      try {
        await camera.dispose();
      } on Object {
        // best effort
      }
    }
    await barcodes?.close();
    await objects?.close();
  }

  /// A barcode counts only when it is inside the aim window, so a neighbouring
  /// pack in the frame is not scanned.
  Future<String?> _readBarcode(BarcodeScanner scanner, InputImage input) async {
    final found = await scanner.processImage(input);
    final aim = _aim;
    for (final barcode in found) {
      final value = barcode.rawValue;
      if (value == null) continue;
      if (_viewport.isEmpty) return value;
      final mapped = mapToViewport(
        barcode.boundingBox,
        upright: _upright,
        viewport: _viewport,
      );
      if (aim.contains(mapped.center)) return value;
    }
    return null;
  }

  /// Any object ML Kit finds in the whole camera view counts (the corner frame
  /// only limits barcodes). ML Kit returns the single most prominent object.
  Future<bool> _hasObject(ObjectDetector detector, InputImage input) async =>
      (await detector.processImage(input)).isNotEmpty;

  Future<void> _onFrame(CameraImage image) async {
    if (_busy || _disposed || !widget.analysisEnabled) return;
    if (widget.controller.capturing) return;
    // Cheapest checks first: drop the frame before any allocation.
    if (!_throttle.shouldProcess(DateTime.now())) return;
    final pipeline = _pipeline;
    final description = _description;
    if (pipeline == null || description == null) return;
    final input = _toInput(image, description);
    if (input == null) return;
    _upright = uprightSize(
      Size(image.width.toDouble(), image.height.toDouble()),
      description.sensorOrientation,
    );
    _busy = true;
    try {
      final outcome = await pipeline.process(input);
      if (_disposed || !widget.analysisEnabled) return;
      switch (outcome) {
        case BarcodeFound(:final value):
          unawaited(
            _intake.submit(value).catchError((Object error) {
              debugPrint('SingleCameraScanner scan failed: $error');
            }),
          );
        case ObjectSteady():
          debugPrint('SCAN object steady: asking the page to suggest');
          widget.onObjectSteady(widget.controller.takeStill);
        case NothingNew():
          break;
      }
    } on Object catch (error) {
      debugPrint('SingleCameraScanner frame failed: $error');
    } finally {
      _busy = false;
    }
  }

  InputImage? _toInput(CameraImage image, CameraDescription camera) {
    final rotation = InputImageRotationValue.fromRawValue(
      camera.sensorOrientation,
    );
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (rotation == null || format == null || image.planes.length != 1) {
      return null;
    }
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _focusAt(TapUpDetails details, Size size) async {
    final camera = _camera;
    if (camera == null) return;
    final point = Offset(
      details.localPosition.dx / size.width,
      details.localPosition.dy / size.height,
    );
    try {
      await camera.setFocusPoint(point);
      await camera.setExposurePoint(point);
    } on Object {
      // not every camera supports a focus point
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _intake.clear();
    _generation++;
    _nativeGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    // An injected lifecycle belongs to the caller (tests); the widget still
    // releases anything it created itself.
    if (_ownsLifecycle) {
      unawaited(_lifecycle.dispose());
    } else {
      unawaited(_stopNative());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    if (failure != null) {
      return _CameraFailed(
        failure: failure,
        onRetry: () => unawaited(_retry()),
      );
    }
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: Text(
            context.l10n.scannerStartingCamera,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
    final preview = camera.value.previewSize!;
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewport = constraints.biggest;
        final aim = _aim;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _focusAt(d, constraints.biggest),
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  // The sensor reports landscape; the app is locked to portrait.
                  width: preview.height,
                  height: preview.width,
                  child: CameraPreview(camera),
                ),
              ),
              IgnorePointer(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fromRect(
                      rect: aim,
                      child: const CornerScanFrame(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CameraFailed extends StatelessWidget {
  const _CameraFailed({required this.failure, required this.onRetry});

  final CameraFailure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                color: Colors.white70,
                size: 40,
              ),
              const SizedBox(height: 8),
              Text(
                failure.title(context.l10n),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                failure.message(context.l10n),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: Icon(
                  failure.opensSettings
                      ? Icons.settings_outlined
                      : Icons.refresh,
                  size: 16,
                ),
                label: Text(failure.actionLabel(context.l10n)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
