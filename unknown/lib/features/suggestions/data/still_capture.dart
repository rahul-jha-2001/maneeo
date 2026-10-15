import 'dart:typed_data';

import 'package:camera/camera.dart';

abstract interface class StillCapture {
  /// One still photo from the back camera, or null when none could be taken.
  Future<Uint8List?> capture();
}

/// Opens the camera, takes one photo and releases the camera again. The caller
/// must have released the camera first (the billing scanner is paused).
final class CameraStillCapture implements StillCapture {
  CameraStillCapture({this.timeout = const Duration(seconds: 8)});

  final Duration timeout;

  @override
  Future<Uint8List?> capture() async {
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return null;
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize().timeout(timeout);
      final shot = await controller.takePicture().timeout(timeout);
      return await shot.readAsBytes();
    } on Object {
      return null;
    } finally {
      try {
        await controller?.dispose();
      } on Object {
        // releasing is best effort
      }
    }
  }
}
