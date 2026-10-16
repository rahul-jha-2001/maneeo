import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:unknown/features/scanner/application/frame_geometry.dart';
import 'package:unknown/features/scanner/application/scan_frame_pipeline.dart';
import 'package:unknown/features/scanner/application/scan_gate.dart';
import 'package:unknown/features/scanner/application/single_camera_controller.dart';
import 'package:unknown/features/scanner/presentation/barcode_scan_window.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart'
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
    this.enableFeedback = false,
    this.onPermissionDenied,
    super.key,
  });

  final SingleCameraController controller;
  final ValueChanged<String> onDetected;
  final ValueChanged<StillGrabber> onObjectSteady;

  /// False while the bill is open, a sheet is up or a scan is being handled:
  /// the camera keeps running but frames are not analysed.
  final bool analysisEnabled;
  final bool enableFeedback;
  final VoidCallback? onPermissionDenied;

  @override
  State<SingleCameraScanner> createState() => _SingleCameraScannerState();
}

class _SingleCameraScannerState extends State<SingleCameraScanner> {
  final _gate = ScanGate();
  CameraController? _camera;
  CameraDescription? _description;
  BarcodeScanner? _barcodes;
  ObjectDetector? _objects;
  ScanFramePipeline<InputImage>? _pipeline;
  Size _viewport = Size.zero;
  Size _upright = Size.zero;
  bool _busy = false;
  bool _disposed = false;
  bool _failed = false;
  int _generation = 0;

  // Debug counters, printed every few seconds so a missing trigger can be traced.
  int _statFrames = 0;
  int _statBarcodesSeen = 0;
  int _statBarcodesInAim = 0;
  int _statObjectChecks = 0;
  int _statObjectsSeen = 0;
  int _statObjectsInAim = 0;
  int _statSkippedDisabled = 0;
  String _statLastBox = '-';
  DateTime _statAt = DateTime.now();

  Rect get _aim => calculateBarcodeScanWindow(
    _viewport,
    layout: BarcodeScanWindowLayout.cameraFirst,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final generation = ++_generation;
    CameraController? camera;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('none', 'No camera');
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      camera = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await camera.initialize();
      if (_disposed || generation != _generation) {
        await camera.dispose();
        return;
      }
      final barcodes = BarcodeScanner(formats: [BarcodeFormat.all]);
      final objects = ObjectDetector(
        options: ObjectDetectorOptions(
          // Single-image mode: stream mode tracks objects across consecutive frames
          // and returns nothing when it is only asked about every third one.
          mode: DetectionMode.single,
          classifyObjects: false,
          multipleObjects: false,
        ),
      );
      _description = back;
      _barcodes = barcodes;
      _objects = objects;
      _pipeline = ScanFramePipeline<InputImage>(
        readBarcode: (input) => _readBarcode(barcodes, input),
        hasObject: (input) => _hasObject(objects, input),
      );
      _camera = camera;
      widget.controller.attach(camera);
      await camera.startImageStream(_onFrame);
      if (mounted) setState(() {});
    } on CameraException catch (error) {
      debugPrint('SingleCameraScanner failed to start: ${error.code}');
      unawaited(camera?.dispose().then((_) {}, onError: (Object _) {}));
      if (error.code.startsWith('CameraAccessDenied')) {
        widget.onPermissionDenied?.call();
      }
      if (mounted) setState(() => _failed = true);
    } on Object catch (error) {
      debugPrint('SingleCameraScanner failed to start: $error');
      unawaited(camera?.dispose().then((_) {}, onError: (Object _) {}));
      if (mounted) setState(() => _failed = true);
    }
  }

  /// A barcode counts only when it is inside the aim window, so a neighbouring
  /// pack in the frame is not scanned.
  Future<String?> _readBarcode(BarcodeScanner scanner, InputImage input) async {
    final found = await scanner.processImage(input);
    final aim = _aim;
    for (final barcode in found) {
      final value = barcode.rawValue;
      if (value == null) continue;
      _statBarcodesSeen++;
      if (_viewport.isEmpty) return value;
      final mapped = mapToViewport(
        barcode.boundingBox,
        upright: _upright,
        viewport: _viewport,
      );
      if (aim.contains(mapped.center)) {
        _statBarcodesInAim++;
        return value;
      }
    }
    return null;
  }

  Future<bool> _hasObject(ObjectDetector detector, InputImage input) async {
    final objects = await detector.processImage(input);
    _statObjectChecks++;
    _statObjectsSeen += objects.length;
    if (_viewport.isEmpty) return objects.isNotEmpty;
    final aim = _aim;
    for (final o in objects) {
      final mapped = mapToViewport(
        o.boundingBox,
        upright: _upright,
        viewport: _viewport,
      );
      _statLastBox =
          'raw=${_fmt(o.boundingBox)} mapped=${_fmt(mapped)} aim=${_fmt(aim)} '
          'viewport=${_viewport.width.round()}x${_viewport.height.round()} '
          'upright=${_upright.width.round()}x${_upright.height.round()}';
      if (objectInAim(mapped, aim)) _statObjectsInAim++;
    }
    // The whole camera view counts: the corner frame only limits barcodes.
    return objects.isNotEmpty;
  }

  String _fmt(Rect r) =>
      '(${r.left.round()},${r.top.round()},${r.right.round()},${r.bottom.round()})';

  void _printStats() {
    final now = DateTime.now();
    if (now.difference(_statAt) < const Duration(seconds: 3)) return;
    debugPrint(
      'SCAN stats frames=$_statFrames disabled=$_statSkippedDisabled '
      'barcodes=$_statBarcodesSeen inAim=$_statBarcodesInAim '
      'objectChecks=$_statObjectChecks objects=$_statObjectsSeen '
      'objectsInAim=$_statObjectsInAim last: $_statLastBox',
    );
    _statFrames = 0;
    _statSkippedDisabled = 0;
    _statBarcodesSeen = 0;
    _statBarcodesInAim = 0;
    _statObjectChecks = 0;
    _statObjectsSeen = 0;
    _statObjectsInAim = 0;
    _statAt = now;
  }

  Future<void> _onFrame(CameraImage image) async {
    _printStats();
    if (!widget.analysisEnabled) _statSkippedDisabled++;
    if (_busy || _disposed || !widget.analysisEnabled) return;
    if (widget.controller.capturing) return;
    _statFrames++;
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
          if (_gate.accept(value, DateTime.now().toUtc())) {
            if (widget.enableFeedback) {
              HapticFeedback.mediumImpact();
              SystemSound.play(SystemSoundType.click);
            }
            widget.onDetected(value.trim());
          }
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
    _generation++;
    final camera = _camera;
    final barcodes = _barcodes;
    final objects = _objects;
    _camera = null;
    if (camera != null) widget.controller.detach(camera);
    unawaited(() async {
      try {
        if (camera != null) {
          try {
            if (widget.controller.torchOn.value) {
              await camera.setFlashMode(FlashMode.off);
            }
          } on Object {
            // best effort
          }
          try {
            await camera.stopImageStream();
          } on Object {
            // already stopped
          }
          await camera.dispose();
        }
        await barcodes?.close();
        await objects?.close();
      } on Object {
        // best effort release
      }
    }());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return _CameraFailed(
        onRetry: () {
          setState(() => _failed = false);
          unawaited(_start());
        },
      );
    }
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Text(
            'Starting camera…',
            style: TextStyle(color: Colors.white),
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
  const _CameraFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.no_photography_outlined,
              color: Colors.white70,
              size: 40,
            ),
            const SizedBox(height: 8),
            const Text(
              'Camera unavailable',
              style: TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
