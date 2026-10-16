import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

/// Takes one photo off the live camera. Null when none could be taken.
typedef StillGrabber = Future<Uint8List?> Function();

/// What the billing page can do with the single-camera scanner's camera: the
/// torch and a photo. The scanner widget attaches its camera here; the page
/// owns this object so the torch button and Suggest keep working while the
/// camera lives inside the widget.
class SingleCameraController {
  final ValueNotifier<bool> torchOn = ValueNotifier(false);
  CameraController? _camera;
  bool _capturing = false;

  /// True while a photo is being taken; the scanner skips frames meanwhile.
  bool get capturing => _capturing;

  void attach(CameraController camera) {
    _camera = camera;
    torchOn.value = false;
  }

  void detach(CameraController camera) {
    if (!identical(_camera, camera)) return;
    _camera = null;
    torchOn.value = false;
  }

  Future<void> toggleTorch() async {
    final camera = _camera;
    if (camera == null) return;
    final next = !torchOn.value;
    await camera.setFlashMode(next ? FlashMode.torch : FlashMode.off);
    torchOn.value = next;
  }

  /// A photo from the running camera, without pausing the scanner.
  Future<Uint8List?> takeStill() async {
    final camera = _camera;
    if (camera == null || _capturing) return null;
    _capturing = true;
    try {
      final shot = await camera.takePicture();
      final bytes = await shot.readAsBytes();
      debugPrint('SCAN still taken: ${bytes.length} bytes');
      return bytes;
    } on Object catch (error) {
      debugPrint('SCAN takePicture failed: $error');
      return null;
    } finally {
      _capturing = false;
    }
  }

  void dispose() => torchOn.dispose();
}
